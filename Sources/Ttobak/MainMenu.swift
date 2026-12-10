import AppKit
import SwiftUI

/// 메뉴바 앱(accessory)에는 기본 메뉴가 없어서 ⌘V·⌘C·⌘X·⌘A·⌘Z가 입력칸까지 가지 않습니다.
/// 화면 위 메뉴 막대에는 보이지 않지만, 단축키는 이 메뉴를 거쳐 입력칸(필드 편집기)으로 갑니다.
enum MainMenu {
    static func install() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: Brand.name)
        appMenu.addItem(withTitle: "\(Brand.name) 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "편집")
        edit.addItem(withTitle: "실행 취소", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "실행 복귀", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "오려두기", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "복사하기", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "붙여넣기", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "모두 선택", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "윈도우")
        window.addItem(withTitle: "닫기", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "최소화", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = window
        main.addItem(windowItem)

        NSApp.mainMenu = main
    }
}

/// 자동 확인 (TTOBAK_EDITTEST=1): 처음 안내 3단계·설정·모델 고르기의 입력칸에 실제 키 이벤트를 보내
/// 타자, ⌘V, ⌘A, ⌘Z, 오른쪽 클릭 메뉴의 '붙여넣기'를 확인하고 결과를 찍은 뒤 끝냅니다.
/// 단축키·메뉴바 아이콘·키체인 저장은 건드리지 않습니다. 클립보드는 잠깐 가짜 글로 바꿨다가 그대로 되돌립니다.
@MainActor
enum EditSelfTest {
    static func run(withMenu: Bool) {
        if withMenu { MainMenu.install() } else { NSApp.mainMenu = nil }
        NSApp.activate(ignoringOtherApps: true)
        spin(0.5)

        let pb = NSPasteboard.general
        let saved = (pb.pasteboardItems ?? []).map { item -> NSPasteboardItem in
            let copy = NSPasteboardItem()
            for t in item.types { if let d = item.data(forType: t) { copy.setData(d, forType: t) } }
            return copy
        }
        defer { pb.clearContents(); if !saved.isEmpty { pb.writeObjects(saved) } }

        let ob = SettingsModel(preview: .openai, key: "")
        ob.onboardingStep = 2
        let st = SettingsModel(preview: .openai, key: "")
        let screens: [(String, AnyView, CGSize)] = [
            ("onboarding-3", AnyView(OnboardingView(model: ob, finish: { _ in }, demoFrame: DemoScript.still, trustedOverride: true)), Theme.onboardingSize),
            ("settings", AnyView(SettingsView(model: st, trustedOverride: true, updates: Updates(preview: nil))), Theme.settingsSize),
            ("picker", AnyView(ModelPickerList(provider: .openrouter, selection: .constant(""), close: {}).background(Surface.page)), CGSize(width: 420, height: 470)),
        ]
        var lines: [String] = ["main menu: \(withMenu ? "on" : "off")"]
        for (name, view, size) in screens {
            let host = NSHostingController(rootView: view)
            host.sizingOptions = []
            let w = NSWindow(contentViewController: host)
            WindowChrome.apply(w, title: name, size: size)
            w.center()
            w.makeKeyAndOrderFront(nil)
            spin(0.6)
            let fields = allFields(in: w.contentView!)
            if fields.isEmpty { lines.append("\(name): no text field found") }
            for f in fields {
                lines.append("\(name) · \(f is NSSecureTextField ? "SecureField" : "TextField(\(f.placeholderString ?? f.placeholderAttributedString?.string ?? "-"))"): "
                             + check(f, in: w, pasteboard: pb))
            }
            w.orderOut(nil)
        }
        let report = lines.joined(separator: "\n")
        print(report)
        fflush(stdout)
        if let path = ProcessInfo.processInfo.environment["TTOBAK_EDITTEST_OUT"] { try? report.write(toFile: path, atomically: true, encoding: .utf8) }
    }

    private static func check(_ f: NSTextField, in w: NSWindow, pasteboard pb: NSPasteboard) -> String {
        w.makeKey()
        guard w.makeFirstResponder(f), let editor = w.fieldEditor(false, for: f) as? NSTextView else { return "could not focus" }
        var out: [String] = []
        if ProcessInfo.processInfo.environment["TTOBAK_EDITTEST_TRACE"] == "1" {
            let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: w.windowNumber,
                                     context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0)!
            print("trace active=\(NSApp.isActive) key=\(NSApp.keyWindow === w) fr=\(type(of: w.firstResponder!)) menuKE=\(NSApp.mainMenu?.performKeyEquivalent(with: e) ?? false) sel=\(editor.selectedRange())")
        }
        // 1) 타자
        for ch in "abc" { send(String(ch), keyCode: 0, mods: [], to: w) }
        out.append("type=\(f.stringValue == "abc" || editor.string == "abc" ? "ok" : "FAIL(\(editor.string.count) chars)")")
        // 2) ⌘A
        send("a", keyCode: 0, mods: .command, to: w)
        out.append("⌘A=\(editor.selectedRange().length == editor.string.count && editor.string.count > 0 ? "ok" : "FAIL")")
        // 3) ⌘V (선택한 abc를 가짜 키로 바꿈)
        pb.clearContents(); pb.setString("sk-test-PASTE", forType: .string)
        send("v", keyCode: 9, mods: .command, to: w)
        out.append("⌘V=\(editor.string == "sk-test-PASTE" ? "ok" : "FAIL(\(editor.string.count) chars)")")
        // 4) ⌘Z — 실행 취소 자체는 진짜 이벤트가 끝날 때 AppKit이 묶음을 닫아야 되므로 여기서는 못 합니다.
        //    확인하는 것: ⌘Z 메뉴 항목이 있고, 입력칸에서 위로 올라가는 응답자 중 하나가 undo:를 받는지.
        var takesUndo = false
        if findItem(NSApp.mainMenu, key: "z", mods: .command) != nil {
            var r: NSResponder? = w.firstResponder
            while let x = r, !takesUndo { takesUndo = x.responds(to: Selector(("undo:"))); r = x.nextResponder }
            if !takesUndo { takesUndo = w.responds(to: Selector(("undo:"))) || w.undoManager != nil }
        }
        out.append("⌘Z=\(takesUndo ? "routed(undo itself not checkable offscreen)" : "FAIL")")
        // 5) 오른쪽 클릭 메뉴의 '붙여넣기'
        let click = NSEvent.mouseEvent(with: .rightMouseDown, location: f.convert(NSPoint(x: 10, y: 10), to: nil), modifierFlags: [],
                                       timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
                                       eventNumber: 0, clickCount: 1, pressure: 1)!
        if let menu = editor.menu(for: click), let item = menu.items.first(where: { $0.action == #selector(NSText.paste(_:)) }) {
            let enabled = editor.validateMenuItem(item)
            editor.selectAll(nil)
            pb.clearContents(); pb.setString("sk-test-MENU", forType: .string)
            if enabled { _ = editor.tryToPerform(item.action!, with: item) }   // 오른쪽 클릭한 입력칸(필드 편집기)에게
            spin(0.1)
            out.append("right-click 붙여넣기=\(enabled ? (editor.string == "sk-test-MENU" ? "ok" : "FAIL(enabled, no text)") : "FAIL(disabled)")")
        } else {
            out.append("right-click 붙여넣기=FAIL(no item)")
        }
        f.stringValue = ""
        return out.joined(separator: " ")
    }

    /// 앱이 앞에 있으면 NSApp.sendEvent가 하는 일 그대로: ⌘ 키는 메뉴에서 맞는 항목을 찾아 키 창의 첫 응답자에게 보냅니다.
    /// (여기서 띄운 앱은 macOS 14+의 '협조적 활성화' 때문에 스스로 앞으로 오지 못해 키 창이 없으므로, 그 마지막 한 걸음만 직접 합니다.)
    private static func send(_ chars: String, keyCode: UInt16, mods: NSEvent.ModifierFlags, to w: NSWindow) {
        if mods.contains(.command), !NSApp.isActive {
            guard let item = findItem(NSApp.mainMenu, key: chars, mods: mods), let action = item.action else { spin(0.05); return }
            var r: NSResponder? = w.firstResponder
            while let x = r, !x.tryToPerform(action, with: item) { r = x.nextResponder }
            spin(0.08)
            return
        }
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: mods, timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: w.windowNumber, context: nil, characters: chars,
                                     charactersIgnoringModifiers: chars, isARepeat: false, keyCode: keyCode)!
            NSApp.sendEvent(e)
        }
        spin(0.08)
    }

    private static func findItem(_ menu: NSMenu?, key: String, mods: NSEvent.ModifierFlags) -> NSMenuItem? {
        for item in menu?.items ?? [] {
            if let sub = findItem(item.submenu, key: key, mods: mods) { return sub }
            if item.keyEquivalent == key && item.keyEquivalentModifierMask == mods.intersection([.command, .shift, .option, .control]) { return item }
        }
        return nil
    }

    private static func allFields(in v: NSView) -> [NSTextField] {
        var out: [NSTextField] = []
        if let f = v as? NSTextField, f.isEditable { out.append(f) }
        for s in v.subviews { out += allFields(in: s) }
        return out
    }

    private static func spin(_ t: Double) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }
}
