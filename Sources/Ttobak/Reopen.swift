import AppKit
import SwiftUI

/// 또박은 Dock 아이콘도 처음 뜨는 창도 없어서, 켜져 있는데 다시 열면 아무 일도 없는 것처럼 보입니다.
/// 다시 열면 창을 앞으로 가져오고, 처음 한 번은 메뉴바 아이콘이 어디 있는지 알려 줍니다.
enum SecondLaunch {
    private static let reopen = Notification.Name("io.github.ttobak.reopen")

    /// 같은 버전이 이미 켜져 있으면 그쪽에 창을 열어 달라고 하고 true (이번 것은 끝내면 됨).
    /// 다른 버전이 켜져 있으면 그것을 끝내고 false — 지금 연 것이 사용자가 쓰려는 것입니다.
    static func handOff() -> Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }      // 앱 묶음 없이 실행한 개발용
        let me = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .filter { $0.processIdentifier != me && !$0.isTerminated }
        guard !others.isEmpty else { return false }
        let mine = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        if let same = others.first(where: { build(of: $0) == mine }) {
            DistributedNotificationCenter.default().postNotificationName(reopen, object: id, userInfo: nil, deliverImmediately: true)
            same.activate()
            return true
        }
        others.forEach { $0.terminate() }
        return false
    }

    static func observe(_ action: @escaping () -> Void) {
        DistributedNotificationCenter.default().addObserver(forName: reopen, object: Bundle.main.bundleIdentifier,
                                                            queue: .main) { _ in action() }
    }

    private static func build(of app: NSRunningApplication) -> String? {
        guard let url = app.bundleURL?.appendingPathComponent("Contents/Info.plist") else { return nil }
        return NSDictionary(contentsOf: url)?["CFBundleVersion"] as? String
    }
}

/// 메뉴바 아이콘을 가리키는 말풍선. 설치하고 처음 켰을 때 한 번만.
final class MenuBarHint {
    private static let shownKey = "menuBarHintShown"
    private var popover: NSPopover?

    func showOnce(from button: NSStatusBarButton) {
        guard !UserDefaults.standard.bool(forKey: Self.shownKey) else { return }
        // 아이콘이 메뉴바에 자리 잡은 뒤에 띄웁니다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, button.window != nil else { return }
            let p = NSPopover()
            p.behavior = .applicationDefined
            let host = NSHostingController(rootView: MenuBarHintView { [weak p] in p?.performClose(nil) })
            host.sizingOptions = .preferredContentSize
            p.contentViewController = host
            p.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            self.popover = p
            UserDefaults.standard.set(true, forKey: Self.shownKey)
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak p] in p?.performClose(nil) }
        }
    }
}

struct MenuBarHintView: View {
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(Brand.name)은 여기 메뉴바에 있어요").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.inkC)
            Text("Dock에는 아이콘이 없어요. 메뉴바에서 안 보이면 \(Brand.name) 앱을 한 번 더 열어 주세요. 설정 창이 떠요.")
                .font(.system(size: 12.5)).foregroundStyle(Theme.ink2C)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("알겠어요", action: close).buttonStyle(CapsulePrimaryStyle(height: 28))
            }
        }
        .padding(16)
        .frame(width: 260)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}
