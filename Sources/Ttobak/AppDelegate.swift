import AppKit
import Combine
import SwiftUI
import TtobakCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let coordinator = Coordinator()
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private let permissionItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let triggerItem = NSMenuItem(title: "", action: #selector(trigger), keyEquivalent: "")
    private let connectionItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let updateItem = NSMenuItem(title: "", action: #selector(openDownloadPage), keyEquivalent: "")
    private let updateNoteItem = NSMenuItem(title: Updates.permissionNote, action: nil, keyEquivalent: "")
    private let updateSeparator = NSMenuItem.separator()
    private var updateWatch: AnyCancellable?
    private let menuBarHint = MenuBarHint()
    private let updateBanner = UpdateBanner()

    func applicationDidFinishLaunching(_ note: Notification) {
        // 이미 켜져 있으면 그쪽에 창을 띄우고 끝냅니다 (단축키·키체인을 건드리기 전에).
        if SecondLaunch.handOff() { NSApp.terminate(nil); return }
        SecondLaunch.observe { [weak self] in self?.showMainWindow() }
        MainMenu.install()      // 입력칸의 ⌘V·⌘C·⌘X·⌘A·⌘Z
        // 예전 이름에서 설정·키 옮기기 (자동 테스트 실행에서는 실제 키체인을 건드리지 않습니다)
        if ProcessInfo.processInfo.environment["TTOBAK_DEBUG"] != "1" { OldName.migrate() }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        refreshStatusIcon()
        // 준비 상태(권한·키)가 바뀌면 메뉴바 아이콘을 바꿉니다. 키체인은 저장할 때만 다시 읽습니다.
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refreshStatusIcon() }
        NotificationCenter.default.addObserver(forName: SettingsModel.saved, object: nil, queue: .main) { [weak self] _ in
            self?.hasKeyCache = nil
            self?.refreshStatusIcon()
        }
        let menu = NSMenu()
        menu.delegate = self
        triggerItem.target = self
        updateItem.target = self
        updateNoteItem.isEnabled = false
        menu.addItem(updateItem)              // 새 버전이 있을 때만 보이는 세 줄
        menu.addItem(updateNoteItem)
        menu.addItem(updateSeparator)
        connectionItem.isEnabled = false
        menu.addItem(connectionItem)          // 지금 어디에 연결돼 있는지 (시안 ②의 머리줄)
        menu.addItem(.separator())
        menu.addItem(triggerItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "설정…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "처음 안내…", action: #selector(openOnboarding), keyEquivalent: "").target = self
        permissionItem.isEnabled = false
        menu.addItem(permissionItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "\(Brand.name) 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu

        coordinator.onNeedsPermission = { [weak self] in self?.openOnboarding() }
        registerTrigger(AppSettings.shared.hotKey)
        if !AppSettings.shared.onboarded || !AXIsProcessTrusted() { openOnboarding() }
        installDebugHooks()
        startUpdateChecks()
        if let button = statusItem.button { menuBarHint.showOnce(from: button) }
    }

    /// Spotlight·Finder에서 켜져 있는 또박을 다시 열었을 때.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return false
    }

    /// 설정이 끝났으면 설정 창, 아니면 처음 안내.
    private func showMainWindow() {
        coordinator.log("reopen")
        if !AppSettings.shared.onboarded || !AXIsProcessTrusted() { openOnboarding() } else { openSettings() }
        announceUpdate()
    }

    /// 켤 때 확인하고, 그 뒤로는 하루에 한 번. 새 버전을 알고 있으면 켤 때 안내 창을 띄웁니다.
    private func startUpdateChecks() {
        updateWatch = Updates.shared.$available.receive(on: DispatchQueue.main).sink { [weak self] v in
            self?.refreshStatusIcon()
            if v == nil { self?.updateBanner.close() }
        }
        coordinator.onHotKey = { [weak self] in self?.updateBanner.close() }
        // 자동 테스트 실행에서는 밖으로 요청을 보내지 않습니다 (지난번에 찾은 버전 안내만).
        guard ProcessInfo.processInfo.environment["TTOBAK_DEBUG"] != "1" else { announceUpdate(); return }
        Updates.shared.checkIfDue(atLaunch: true) { [weak self] in self?.announceUpdate() }
        TonePrompts.shared.checkIfDue(atLaunch: true)
        // 30분마다 때가 됐는지만 봅니다. 실제 요청은 마지막 확인에서 하루가 지나야 나갑니다.
        Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { _ in
            Updates.shared.checkIfDue(atLaunch: false)
            TonePrompts.shared.checkIfDue(atLaunch: false)
        }
    }

    /// 켤 때와 다시 열 때. 교정 패널이 떠 있으면 그 위에 띄우지 않고 잠시 뒤에 다시 봅니다.
    private func announceUpdate() {
        guard let version = Updates.shared.available else { return }
        if coordinator.isPanelVisible {
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in self?.announceUpdate() }
            return
        }
        coordinator.log("update banner \(version)")
        updateBanner.show(version)
    }

    @objc private func openDownloadPage() { Updates.shared.openDownloadPage() }

    private var hasKeyCache: Bool?
    private var shownIcon: (ready: Bool, update: Bool)?

    private var hasKey: Bool {
        if let c = hasKeyCache { return c }
        let s = AppSettings.shared
        let v = !s.key(for: s.provider).isEmpty
        hasKeyCache = v
        return v
    }

    /// 메뉴바 아이콘: 준비됨 = 캐럿 그대로, 준비 안 됨(권한이나 키 없음) = 캐럿 35%. 크기·자리는 같음.
    /// 새 버전이 있으면 오른쪽 위에 작은 점.
    private func refreshStatusIcon() {
        Permission.remember()
        let ready = AXIsProcessTrusted() && hasKey
        let update = Updates.shared.available != nil
        guard shownIcon.map({ $0 != (ready, update) }) ?? true, let b = statusItem.button else { return }
        shownIcon = (ready, update)
        let name = ready ? "MenuBarIconTemplate" : "MenuBarIconTemplate-notready"
        let img = Bundle.main.image(forResource: name)
            ?? NSImage(systemSymbolName: "character.cursor.ibeam.ko", accessibilityDescription: nil)
        img?.isTemplate = true
        img?.size = NSSize(width: 18, height: 18)
        let label = (ready ? Brand.name : "\(Brand.name) — 준비 안 됨") + (update ? " — 새 버전 있음" : "")
        let shown = update ? img.map(Self.dotted) : img
        shown?.accessibilityDescription = label
        b.image = shown
    }

    /// 아이콘 옆 위쪽에 점을 하나 붙입니다 (아이콘의 캐럿을 가리지 않게 폭을 넓힘). 템플릿이라 메뉴바 색을 따릅니다.
    static func dotted(_ base: NSImage) -> NSImage {
        let img = NSImage(size: NSSize(width: base.size.width + 5, height: base.size.height), flipped: false) { rect in
            base.draw(in: NSRect(origin: .zero, size: base.size))
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: rect.maxX - 5, y: rect.maxY - 6, width: 5, height: 5)).fill()
            return true
        }
        img.isTemplate = true
        return img
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let newer = Updates.shared.available
        for item in [updateItem, updateNoteItem, updateSeparator] { item.isHidden = newer == nil }
        updateItem.title = newer.map(UpdateCheck.headline) ?? ""
        triggerItem.title = "지금 입력창 교정  \(AppSettings.shared.hotKey.display)"
        let s = AppSettings.shared
        let ready = AXIsProcessTrusted() && hasKey
        let dot = NSAttributedString(string: "● ", attributes: [.foregroundColor: ready ? Theme.accent : NSColor(srgbRed: 0xC7 / 255, green: 0xC7 / 255, blue: 0xCC / 255, alpha: 1),
                                                                  .font: NSFont.systemFont(ofSize: 9)])
        let text = NSMutableAttributedString(attributedString: dot)
        text.append(NSAttributedString(string: ready ? "\(s.provider.displayName) · \(s.config().model) 연결됨" : "준비 안 됨 — 처음 안내를 열어 주세요",
                                       attributes: [.foregroundColor: Theme.ink2, .font: NSFont.systemFont(ofSize: 12)]))
        connectionItem.attributedTitle = text
        permissionItem.title = AXIsProcessTrusted() ? "손쉬운 사용: 허용됨" : "손쉬운 사용: 필요함 (처음 안내 참고)"
    }

    @discardableResult
    private func registerTrigger(_ spec: HotKeySpec) -> Bool {
        let ok = HotKeyCenter.shared.register(.trigger, keyCode: spec.keyCode, modifiers: spec.modifiers) { [weak self] in
            self?.coordinator.hotKeyPressed()
        }
        coordinator.log("hotkey \(spec.display) registered=\(ok)")
        return ok
    }

    @objc private func trigger() { coordinator.hotKeyPressed() }

    /// 설정 창과 처음 안내가 같은 값을 보도록 하나만 둡니다.
    private lazy var settingsModel: SettingsModel = {
        let model = SettingsModel()
        model.onHotKeyChange = { [weak self] spec in
            guard let spec else { HotKeyCenter.shared.unregister(.trigger); return true }
            return self?.registerTrigger(spec) ?? false
        }
        return model
    }()

    @objc func openSettings() {
        if settingsWindow == nil {
            settingsWindow = makeWindow(title: "\(Brand.name) 설정", size: Theme.settingsSize,
                                        view: SettingsView(model: settingsModel, openGuide: { [weak self] in self?.openOnboarding() }))
        }
        show(settingsWindow!)
    }

    @objc func openOnboarding() {
        if onboardingWindow == nil {
            let view = OnboardingView(model: settingsModel, finish: { [weak self] complete in
                // 권한과 키 확인이 모두 끝났을 때만 완료로 기록 → 아니면 다음 실행 때 다시 엽니다.
                AppSettings.shared.onboarded = complete
                self?.onboardingWindow?.close()
            })
            onboardingWindow = makeWindow(title: "\(Brand.name) 시작하기", size: Theme.onboardingSize, view: view)
        }
        if Permission.isStale { settingsModel.onboardingStep = 1 }      // 업데이트 뒤에는 권한 단계부터
        show(onboardingWindow!)
    }

    private func makeWindow<V: View>(title: String, size: CGSize, view: V) -> NSWindow {
        let host = NSHostingController(rootView: view)
        host.sizingOptions = []                 // 바탕이 제목 막대까지 덮으므로 창 크기는 디자인 크기 그대로
        let w = NSWindow(contentViewController: host)
        WindowChrome.apply(w, title: title, size: size)
        w.isReleasedWhenClosed = false
        w.center()
        return w
    }

    private func show(_ w: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    /// 자동 테스트용: 보이는 창을 PNG로 저장 (TTOBAK_SNAPSHOT_DIR).
    private func snapshotWindows() {
        guard let dir = ProcessInfo.processInfo.environment["TTOBAK_SNAPSHOT_DIR"] else { return }
        for (i, w) in NSApp.windows.enumerated() where w.isVisible {
            guard let view = w.contentView?.superview ?? w.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            let name = w.title.isEmpty ? "panel" : w.title.replacingOccurrences(of: " ", with: "_")
            let url = URL(fileURLWithPath: dir).appendingPathComponent("win\(i)-\(name).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            coordinator.log("snapshot \(url.lastPathComponent) frame=\(w.frame)")
        }
    }

    /// 자동 테스트용. TTOBAK_DEBUG=1로 실행했을 때만, 단축키·Tab·Esc와 같은 동작을 알림으로 부를 수 있습니다.
    private func installDebugHooks() {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["TTOBAK_DEBUG"] == "1" else { return }
        let c = DistributedNotificationCenter.default()
        let actions: [String: () -> Void] = [
            "ttobak.debug.hotkey": { [weak self] in self?.coordinator.hotKeyPressed() },
            "ttobak.debug.apply": { [weak self] in self?.coordinator.applyShowing() },
            "ttobak.debug.tonenext": { [weak self] in self?.coordinator.stepTone(1) },
            "ttobak.debug.toneprev": { [weak self] in self?.coordinator.stepTone(-1) },
            "ttobak.debug.dismiss": { [weak self] in self?.coordinator.dismiss() },
            "ttobak.debug.state": { [weak self] in self.map { $0.coordinator.log("state " + $0.coordinator.debugState) } },
            "ttobak.debug.settings": { [weak self] in self?.openSettings() },
            "ttobak.debug.onboarding": { [weak self] in self?.openOnboarding() },
            "ttobak.debug.check": { [weak self] in
                guard let m = self?.settingsModel else { return }
                m.checkKey()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.coordinator.log("keycheck \(m.check)") }
            },
            "ttobak.debug.next": { [weak self] in
                guard let m = self?.settingsModel else { return }
                m.onboardingStep = (m.onboardingStep + 1) % 6
            },
            "ttobak.debug.snapshot": { [weak self] in self?.snapshotWindows() },
        ]
        for (name, action) in actions {
            c.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { _ in action() }
        }
        coordinator.log("debug hooks on, trusted=\(AXIsProcessTrusted())")
        #endif
    }
}
