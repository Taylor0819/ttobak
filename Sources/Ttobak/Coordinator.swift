import AppKit
import TtobakCore

/// 단축키 한 번 → 맞춤법 교정본, 한 번 더 → AI 정제본(번갈아). Tab 적용, Esc 닫기.
final class Coordinator {
    /// 처음 안내 5단계(써 보기)가 듣는 알림. userInfo["event"] = "correct" | "refine" | "apply".
    /// 또박 자신의 창(써 보기 칸)에서 일어난 일만 보냅니다.
    static let tryProgress = Notification.Name("Coordinator.tryProgress")
    private let panel = Panel()
    private let client = LLMClient(appTitle: Brand.asciiName)
    private var session: FieldSession?
    private var results: [Mode: String] = [:]
    private var mode: Mode = .correct
    private var loading: Mode?
    private var task: Task<Void, Never>?
    private var monitors: [Any] = []
    private var autoHide: DispatchWorkItem?
    private var lastStreamDraw = Date.distantPast

    var onNeedsPermission: (() -> Void)?
    var onHotKey: (() -> Void)?
    var isPanelVisible: Bool { panel.isVisible }

    init() {
        // 다른 앱으로 바꾸거나, 패널 밖을 클릭하거나, 계속 타이핑하면 닫습니다.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] note in
            guard let self, self.panel.isVisible else { return }
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.processIdentifier != self.session?.pid { self.dismiss() }
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            guard let self, self.panel.isVisible, !self.panel.frame.contains(NSEvent.mouseLocation) else { return }
            self.dismiss()
        }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] _ in
            // 등록한 단축키(Tab·Esc·트리거)는 여기 오지 않습니다. 그 밖의 키를 치면 글이 바뀌니 닫습니다.
            guard let self, self.panel.isVisible else { return }
            self.dismiss()
        }) { monitors.append(m) }
    }

    private var hotKeyText: String { AppSettings.shared.hotKey.display }

    // MARK: 단축키

    func hotKeyPressed() {
        onHotKey?()
        if panel.isVisible, let s = session, AXField.isStillFocused(s) {
            if loading != nil { return }          // 요청 중에는 무시
            switchMode()
        } else {
            start()
        }
    }

    private func start() {
        cancelRequest()
        results = [:]
        mode = .correct
        do {
            let s = try AXField.capture()
            session = s
            panel.setAnchor(field: s.fieldFrame, caret: s.caretFrame)
            log("capture app=\(s.bundleID) selection=\(s.usedSelection) chars=\(s.source.count)")
            request(.correct)
        } catch let e as CaptureError {
            session = nil
            if e == .notTrusted { onNeedsPermission?() }
            panel.setAnchor(field: nil, caret: nil)
            showTransient(e.message, isError: e != .empty && e != .terminal)
            log("capture failed: \(e)")
        } catch {
            session = nil
        }
    }

    private func switchMode() {
        let next = mode.other
        if results[next] != nil {
            mode = next
            render()
        } else {
            request(next)
        }
    }

    private func request(_ m: Mode) {
        guard let s = session else { return }
        loading = m
        autoHide?.cancel()
        panel.showLoading(m, hotKey: hotKeyText)
        setKeys(apply: false)
        let config = AppSettings.shared.config()
        let source = s.source
        task = Task { [weak self] in
            do {
                let raw = try await self?.client.complete(mode: m, text: source, config: config, onPartial: { partial in
                    DispatchQueue.main.async { self?.stream(partial, mode: m, session: s) }
                }) ?? ""
                let cleaned = try Prompts.clean(source: source, output: raw, mode: m)
                await MainActor.run {
                    guard let self, self.session === s, self.loading == m else { return }
                    self.results[m] = cleaned
                    self.mode = m
                    self.loading = nil
                    self.render()
                }
            } catch is CancellationError {
                return
            } catch {
                let msg: String
                if let e = error as? Prompts.CleanError {
                    msg = e == .lineBreaksChanged ? "모델이 줄바꿈을 바꿔서 결과를 쓰지 않았어요. 다시 눌러 주세요." : "모델이 빈 답을 보냈어요."
                } else {
                    msg = error.localizedDescription
                }
                await MainActor.run {
                    guard let self, self.session === s, self.loading == m else { return }
                    self.loading = nil
                    self.panel.showMessage(msg, isError: true, mode: m)
                    self.setKeys(apply: false)
                    self.log("request failed: \(msg)")
                }
            }
        }
    }

    /// 받는 중인 글을 보여 줍니다. Tab은 다 받은 뒤에만 켭니다 (중간에 넣으면 뒷부분이 사라지므로).
    private func stream(_ text: String, mode m: Mode, session s: FieldSession) {
        guard session === s, loading == m, Date().timeIntervalSince(lastStreamDraw) > 0.08 else { return }
        lastStreamDraw = Date()
        panel.showStreaming(m, text: text, hotKey: hotKeyText)
    }

    private func render() {
        guard let s = session, let r = results[mode] else { return }
        panel.showResult(mode, source: s.source, result: r, hotKey: hotKeyText, otherReady: results[mode.other] != nil)
        setKeys(apply: r != s.source)
        if s.pid == getpid() { NotificationCenter.default.post(name: Self.tryProgress, object: nil, userInfo: ["event": mode.rawValue]) }
        log("show mode=\(mode.rawValue) changed=\(r != s.source) chars=\(r.count)")   // 글 내용은 남기지 않음
    }

    // MARK: Tab / Esc

    func applyShowing() {
        guard let s = session, let r = results[mode], r != s.source, loading == nil else { return }
        let applied = mode
        dismiss()
        switch AXField.apply(r, to: s) {
        case .success(let path):
            if s.pid == getpid() { NotificationCenter.default.post(name: Self.tryProgress, object: nil, userInfo: ["event": "apply"]) }
            log("applied mode=\(applied.rawValue) path=\(path.rawValue) app=\(s.bundleID)")
        case .failure(let f):
            session = s
            showTransient(f.message, isError: true)
            log("apply failed: \(f.message)")
        }
    }

    func dismiss() {
        cancelRequest()
        autoHide?.cancel()
        panel.hide()
        setKeys(apply: false, esc: false)
        session = nil
        results = [:]
    }

    private func cancelRequest() {
        task?.cancel()
        task = nil
        loading = nil
    }

    /// Tab·Esc는 패널이 떠 있을 때만 가로챕니다. 그 밖에는 평소처럼 앱으로 갑니다.
    private func setKeys(apply: Bool, esc: Bool = true) {
        let hk = HotKeyCenter.shared
        if apply {
            hk.register(.apply, keyCode: 48, modifiers: 0) { [weak self] in self?.applyShowing() }   // Tab
        } else {
            hk.unregister(.apply)
        }
        if esc {
            hk.register(.dismiss, keyCode: 53, modifiers: 0) { [weak self] in self?.dismiss() }      // Esc
        } else {
            hk.unregister(.dismiss)
        }
    }

    private func showTransient(_ text: String, isError: Bool) {
        panel.showMessage(text, isError: isError)
        setKeys(apply: false)
        let work = DispatchWorkItem { [weak self] in self?.dismiss() }
        autoHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
    }

    // MARK: 디버그 (TTOBAK_DEBUG=1 일 때만 로그)

    func log(_ s: String) {
        guard ProcessInfo.processInfo.environment["TTOBAK_DEBUG"] == "1" else { return }
        FileHandle.standardError.write(Data("[ttobak] \(s)\n".utf8))
    }

    var debugState: String {
        "trusted=\(AXIsProcessTrusted()) visible=\(panel.isVisible) mode=\(mode.rawValue) loading=\(loading?.rawValue ?? "-") " +
        "results=\(results.keys.map(\.rawValue).sorted()) tab=\(HotKeyCenter.shared.isRegistered(.apply)) esc=\(HotKeyCenter.shared.isRegistered(.dismiss))"
    }
}
