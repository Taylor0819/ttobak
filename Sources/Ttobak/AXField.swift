import AppKit
import ApplicationServices
import Carbon.HIToolbox
import TtobakCore

/// 단축키를 누른 순간의 입력창.
final class FieldSession {
    let element: AXUIElement
    let pid: pid_t
    let appName: String
    let bundleID: String
    let source: String          // 읽은 글 (선택 영역 또는 입력창 전체)
    let usedSelection: Bool
    let fieldFrame: CGRect?     // AX 좌표 (주 화면 왼쪽 위 기준)
    let caretFrame: CGRect?
    /// 이 앱 자기 창(처음 안내의 ‘써 보기’ 칸)일 때는 AX 대신 직접 다룹니다.
    weak var localView: NSTextView?
    let localRange: NSRange

    init(element: AXUIElement, pid: pid_t, appName: String, bundleID: String, source: String,
         usedSelection: Bool, fieldFrame: CGRect?, caretFrame: CGRect?,
         localView: NSTextView? = nil, localRange: NSRange = NSRange(location: 0, length: 0)) {
        self.element = element; self.pid = pid; self.appName = appName; self.bundleID = bundleID
        self.source = source; self.usedSelection = usedSelection
        self.fieldFrame = fieldFrame; self.caretFrame = caretFrame
        self.localView = localView; self.localRange = localRange
    }
}

enum CaptureError: Error {
    case notTrusted, noFocus, secure, noText, empty, terminal

    var message: String {
        switch self {
        case .notTrusted: return "손쉬운 사용 권한이 필요해요. 메뉴바 \(Brand.name) → 처음 안내를 열어 주세요."
        case .noFocus: return "글을 쓰는 입력창을 찾지 못했어요. 입력창을 한 번 클릭한 뒤 다시 눌러 주세요."
        case .secure: return "비밀번호 칸이나 보안 입력 중에는 읽지 않아요."
        case .noText: return "이 입력창은 글을 읽을 수 없게 되어 있어요. 고칠 부분을 선택한 뒤 다시 눌러 보세요."
        case .empty: return "입력창이 비어 있어요."
        case .terminal: return "터미널에 친 글은 읽을 수 없어요. 메모나 메신저 같은 입력창에서 써 주세요."
        }
    }
}

enum ApplyPath: String { case accessibility = "손쉬운 사용", paste = "붙여넣기" }

struct ApplyFailure: Error { let message: String; init(_ m: String) { message = m } }

enum AXField {
    // MARK: 읽기

    static func capture() throws -> FieldSession {
        guard AXIsProcessTrusted() else { throw CaptureError.notTrusted }
        // 보안 입력(비밀번호 칸 등)이 켜져 있으면 아무것도 읽지 않습니다.
        if IsSecureEventInputEnabled() { throw CaptureError.secure }

        guard let front = NSWorkspace.shared.frontmostApplication else { throw CaptureError.noFocus }
        let pid = front.processIdentifier
        if pid == getpid() { return try captureLocal() }
        let appEl = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appEl, 1.0)
        // Electron 앱은 이 값을 켜야 접근성 트리를 내보냅니다. 다른 앱에는 영향이 없습니다.
        AXUIElementSetAttributeValue(appEl, "AXManualAccessibility" as CFString, kCFBooleanTrue)

        var focused: AXUIElement? = copy(appEl, kAXFocusedUIElementAttribute).map { $0 as! AXUIElement }
        if focused == nil {
            let sys = AXUIElementCreateSystemWide()
            AXUIElementSetMessagingTimeout(sys, 1.0)
            focused = copy(sys, kAXFocusedUIElementAttribute).map { $0 as! AXUIElement }
        }
        guard let el = focused else { throw CaptureError.noFocus }
        AXUIElementSetMessagingTimeout(el, 1.0)
        if isSecure(el) { throw CaptureError.secure }

        let selected = string(el, kAXSelectedTextAttribute) ?? ""
        let usedSelection = !selected.isEmpty
        let text: String
        if usedSelection {
            text = selected
        } else {
            if TerminalField.isTerminal(domClasses: copy(el, "AXDOMClassList") as? [String] ?? [],
                                        description: string(el, kAXDescriptionAttribute) ?? "",
                                        bundleID: front.bundleIdentifier ?? "") { throw CaptureError.terminal }
            guard isEditable(el), let v = string(el, kAXValueAttribute) else { throw CaptureError.noText }
            text = v
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CaptureError.empty }

        return FieldSession(element: el, pid: pid, appName: front.localizedName ?? "앱",
                            bundleID: front.bundleIdentifier ?? "", source: text.replacingOccurrences(of: "\r\n", with: "\n"),
                            usedSelection: usedSelection, fieldFrame: frame(el), caretFrame: caretFrame(el))
    }

    /// 자기 창의 입력칸 (NSTextView). 자기 프로세스에 AX로 묻지 않습니다.
    private static func captureLocal() throws -> FieldSession {
        guard let tv = NSApp.keyWindow?.firstResponder as? NSTextView, tv.isEditable else { throw CaptureError.noFocus }
        if tv.window?.firstResponder is NSSecureTextField { throw CaptureError.secure }
        let full = tv.string as NSString
        let sel = tv.selectedRange()
        let usedSelection = sel.length > 0
        let range = usedSelection ? sel : NSRange(location: 0, length: full.length)
        let text = full.substring(with: range)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CaptureError.empty }
        var axFrame: CGRect?
        if let win = tv.window {
            let onScreen = win.convertToScreen(tv.convert(tv.visibleRect, to: nil))
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            axFrame = CGRect(x: onScreen.minX, y: primaryHeight - onScreen.maxY, width: onScreen.width, height: onScreen.height)
        }
        return FieldSession(element: AXUIElementCreateApplication(getpid()), pid: getpid(), appName: Brand.name,
                            bundleID: Bundle.main.bundleIdentifier ?? "", source: text, usedSelection: usedSelection,
                            fieldFrame: axFrame, caretFrame: nil, localView: tv, localRange: range)
    }

    static func isSecure(_ el: AXUIElement) -> Bool {
        let role = string(el, kAXRoleAttribute) ?? ""
        let subrole = string(el, kAXSubroleAttribute) ?? ""
        return subrole == (kAXSecureTextFieldSubrole as String) || role.contains("Secure") || subrole.contains("Secure")
    }

    static func isEditable(_ el: AXUIElement) -> Bool {
        let role = string(el, kAXRoleAttribute) ?? ""
        if [kAXTextFieldRole as String, kAXTextAreaRole as String, kAXComboBoxRole as String, "AXSearchField"].contains(role) { return true }
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(el, kAXValueAttribute as CFString, &settable) == .success && settable.boolValue
    }

    /// 지금 포커스된 입력창이 세션의 그 입력창인지.
    static func isStillFocused(_ s: FieldSession) -> Bool {
        if s.pid == getpid() { return s.localView != nil && NSApp.keyWindow?.firstResponder === s.localView }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == s.pid else { return false }
        let appEl = AXUIElementCreateApplication(s.pid)
        AXUIElementSetMessagingTimeout(appEl, 1.0)
        guard let v = copy(appEl, kAXFocusedUIElementAttribute) else { return false }
        return CFEqual(v, s.element)
    }

    /// 지금 입력창(또는 선택 영역)의 글. 세션을 연 뒤 글이 바뀌었는지 확인할 때 씁니다.
    static func currentText(_ s: FieldSession) -> String? {
        if let tv = s.localView {
            let full = tv.string as NSString
            guard NSMaxRange(s.localRange) <= full.length else { return nil }
            return full.substring(with: s.localRange)
        }
        let raw = s.usedSelection ? string(s.element, kAXSelectedTextAttribute) : string(s.element, kAXValueAttribute)
        return raw?.replacingOccurrences(of: "\r\n", with: "\n")
    }

    // MARK: 쓰기

    /// 먼저 손쉬운 사용으로 값을 바꾸고, 앱이 거부하거나 반영되지 않으면 붙여넣기로 바꿉니다.
    static func apply(_ newText: String, to s: FieldSession) -> Result<ApplyPath, ApplyFailure> {
        guard isStillFocused(s) else { return .failure(ApplyFailure("입력창이 바뀌어서 반영하지 않았어요.")) }
        if let now = currentText(s), now != s.source {
            return .failure(ApplyFailure("그사이 글이 바뀌어서 반영하지 않았어요. 단축키를 다시 눌러 주세요."))
        }
        if let tv = s.localView {
            // 되돌리기(⌘Z)가 되도록 텍스트 뷰의 편집 경로로 바꿉니다.
            if tv.shouldChangeText(in: s.localRange, replacementString: newText) {
                tv.replaceCharacters(in: s.localRange, with: newText)
                tv.didChangeText()
            }
            return .success(.accessibility)
        }
        if tryAccessibility(newText, s) { return .success(.accessibility) }
        return pasteFallback(newText, s)
    }

    private static func tryAccessibility(_ newText: String, _ s: FieldSession) -> Bool {
        let before = string(s.element, kAXValueAttribute)
        if s.usedSelection {
            guard AXUIElementSetAttributeValue(s.element, kAXSelectedTextAttribute as CFString, newText as CFString) == .success
            else { return false }
            guard let after = string(s.element, kAXValueAttribute)?.replacingOccurrences(of: "\r\n", with: "\n") else { return false }
            return after.contains(newText) && (before != after || newText == s.source)
        } else {
            guard AXUIElementSetAttributeValue(s.element, kAXValueAttribute as CFString, newText as CFString) == .success
            else { return false }
            let after = string(s.element, kAXValueAttribute)?.replacingOccurrences(of: "\r\n", with: "\n")
            return after == newText
        }
    }

    private static func pasteFallback(_ newText: String, _ s: FieldSession) -> Result<ApplyPath, ApplyFailure> {
        if !s.usedSelection {
            // 입력창 전체를 고칠 때: 손쉬운 사용으로 전체 선택을 시도하고, 안 되면 ⌘A.
            let len = (s.source as NSString).length
            var range = CFRange(location: 0, length: len)
            let rangeOK = AXValueCreate(.cfRange, &range).map {
                AXUIElementSetAttributeValue(s.element, kAXSelectedTextRangeAttribute as CFString, $0) == .success
            } ?? false
            let sel = string(s.element, kAXSelectedTextAttribute)?.replacingOccurrences(of: "\r\n", with: "\n")
            if !(rangeOK && sel == s.source) { postKey(kVK_ANSI_A, flags: .maskCommand) }
        }

        let pb = NSPasteboard.general
        let saved: [NSPasteboardItem] = (pb.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for t in item.types { if let d = item.data(forType: t) { copy.setData(d, forType: t) } }
            return copy
        }
        pb.clearContents()
        pb.setString(newText, forType: .string)
        let ours = pb.changeCount

        // ⌘A가 처리될 틈을 준 뒤 붙여넣고, 붙여넣기가 끝난 뒤 클립보드를 되돌립니다.
        usleep(60_000)
        postKey(kVK_ANSI_V, flags: .maskCommand)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            guard pb.changeCount == ours else { return } // 그사이 사용자가 복사했으면 건드리지 않음
            pb.clearContents()
            if !saved.isEmpty { pb.writeObjects(saved) }
        }
        return .success(.paste)
    }

    private static func postKey(_ key: Int, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .combinedSessionState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(key), keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(key), keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    // MARK: 위치

    static func frame(_ el: AXUIElement) -> CGRect? {
        guard let p = copy(el, kAXPositionAttribute), let z = copy(el, kAXSizeAttribute) else { return nil }
        var pt = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &pt), AXValueGetValue(z as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: pt, size: size)
    }

    static func caretFrame(_ el: AXUIElement) -> CGRect? {
        guard let r = copy(el, kAXSelectedTextRangeAttribute) else { return nil }
        var range = CFRange()
        guard AXValueGetValue(r as! AXValue, .cfRange, &range) else { return nil }
        range.length = max(range.length, 1)
        guard let param = AXValueCreate(.cfRange, &range) else { return nil }
        var out: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(el, kAXBoundsForRangeParameterizedAttribute as CFString, param, &out) == .success,
              let v = out else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(v as! AXValue, .cgRect, &rect), rect.width >= 0, rect.height > 0 else { return nil }
        return rect
    }

    // MARK: 도우미

    static func copy(_ el: AXUIElement, _ attr: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success ? v : nil
    }

    static func string(_ el: AXUIElement, _ attr: String) -> String? {
        copy(el, attr) as? String
    }
}
