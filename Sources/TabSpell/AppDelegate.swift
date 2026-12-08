import AppKit
import SwiftUI
import TabSpellCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let coordinator = Coordinator()
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private let permissionItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let triggerItem = NSMenuItem(title: "", action: #selector(trigger), keyEquivalent: "")
    private let connectionItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.image = NSImage(systemSymbolName: "character.cursor.ibeam.ko", accessibilityDescription: Brand.name)
                ?? NSImage(systemSymbolName: "text.cursor", accessibilityDescription: Brand.name)
            b.image?.isTemplate = true
        }
        let menu = NSMenu()
        menu.delegate = self
        triggerItem.target = self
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
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        triggerItem.title = "지금 입력창 교정  \(AppSettings.shared.hotKey.display)"
        let s = AppSettings.shared
        let hasKey = !s.key(for: s.provider).isEmpty
        let dot = NSAttributedString(string: "● ", attributes: [.foregroundColor: hasKey ? Theme.accent : Theme.ink3,
                                                                  .font: NSFont.systemFont(ofSize: 9)])
        let text = NSMutableAttributedString(attributedString: dot)
        text.append(NSAttributedString(string: hasKey ? "\(s.provider.displayName) · \(s.config().model) 연결됨" : "모델이 연결되지 않았어요",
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
            settingsWindow = makeWindow(title: "\(Brand.name) 설정", view: SettingsView(model: settingsModel))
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
            onboardingWindow = makeWindow(title: "\(Brand.name) 시작하기", view: view)
        }
        show(onboardingWindow!)
    }

    private func makeWindow<V: View>(title: String, view: V) -> NSWindow {
        let w = NSWindow(contentViewController: NSHostingController(rootView: view))
        w.title = title
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.center()
        return w
    }

    private func show(_ w: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    /// 자동 테스트용: 보이는 창을 PNG로 저장 (TABSPELL_SNAPSHOT_DIR).
    private func snapshotWindows() {
        guard let dir = ProcessInfo.processInfo.environment["TABSPELL_SNAPSHOT_DIR"] else { return }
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

    /// 자동 테스트용. TABSPELL_DEBUG=1로 실행했을 때만, 단축키·Tab·Esc와 같은 동작을 알림으로 부를 수 있습니다.
    private func installDebugHooks() {
        guard ProcessInfo.processInfo.environment["TABSPELL_DEBUG"] == "1" else { return }
        let c = DistributedNotificationCenter.default()
        let actions: [String: () -> Void] = [
            "tabspell.debug.hotkey": { [weak self] in self?.coordinator.hotKeyPressed() },
            "tabspell.debug.apply": { [weak self] in self?.coordinator.applyShowing() },
            "tabspell.debug.dismiss": { [weak self] in self?.coordinator.dismiss() },
            "tabspell.debug.state": { [weak self] in self.map { $0.coordinator.log("state " + $0.coordinator.debugState) } },
            "tabspell.debug.settings": { [weak self] in self?.openSettings() },
            "tabspell.debug.onboarding": { [weak self] in self?.openOnboarding() },
            "tabspell.debug.check": { [weak self] in
                guard let m = self?.settingsModel else { return }
                m.checkKey()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.coordinator.log("keycheck \(m.check)") }
            },
            "tabspell.debug.next": { [weak self] in
                guard let m = self?.settingsModel else { return }
                m.onboardingStep = (m.onboardingStep + 1) % 5
            },
            "tabspell.debug.snapshot": { [weak self] in self?.snapshotWindows() },
        ]
        for (name, action) in actions {
            c.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { _ in action() }
        }
        coordinator.log("debug hooks on, trusted=\(AXIsProcessTrusted())")
    }
}
