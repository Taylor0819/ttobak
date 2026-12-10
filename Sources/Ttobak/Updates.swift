import AppKit
import SwiftUI
import TtobakCore

/// 새 버전이 있는지 켤 때와 하루 한 번 GitHub에 확인합니다. 알려 주기만 하고, 저절로 받지 않습니다.
final class Updates: ObservableObject {
    static let shared = Updates()
    static let permissionNote = "업데이트하면 권한을 다시 줘야 해요."
    /// 안내 창에서 쓰는 긴 설명.
    static let permissionHelp = "\(permissionNote) 목록에 또박이 켜져 있어도 예전 버전의 것이에요. 또박을 고르고 [−]로 지운 뒤, 다시 켜 주세요."

    enum Manual: Equatable { case idle, checking, latest, newer, failed }

    @Published private(set) var enabled: Bool
    /// 지금 앱보다 새로운 버전. 없으면 nil.
    @Published private(set) var available: String?
    /// ‘지금 확인’을 누른 결과.
    @Published private(set) var manual: Manual = .idle

    private let defaults: UserDefaults?
    private let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private let session = URLSession(configuration: .ephemeral)      // 쿠키·캐시를 남기지 않음

    private init() {
        let d = UserDefaults.standard
        defaults = d
        enabled = d.object(forKey: "updateCheck") as? Bool ?? true
        // 지난번에 찾은 버전은 다시 묻지 않고도 보여 줍니다. 업데이트한 뒤에는 비교에서 걸러집니다.
        if enabled, let v = d.string(forKey: "updateLatest"), UpdateCheck.isNewer(v, than: current) { available = v }
    }

    /// 화면 미리보기 전용: 설정을 읽지도 쓰지도 않습니다.
    init(preview available: String?, manual: Manual = .idle) {
        defaults = nil
        enabled = true
        self.available = available
        self.manual = manual
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        defaults?.set(on, forKey: "updateCheck")
        manual = .idle
        if on {
            checkIfDue(atLaunch: true)
        } else {
            available = nil
            defaults?.removeObject(forKey: "updateLatest")
        }
    }

    /// 켤 때, 그리고 켜져 있는 동안 주기적으로 부릅니다. 때가 됐을 때만 실제로 묻고, 실패는 조용히 넘깁니다.
    /// `then`은 묻지 않았든, 답을 받았든, 실패했든 끝나면 한 번 불립니다.
    func checkIfDue(atLaunch: Bool, then: @escaping () -> Void = {}) {
        guard enabled, let defaults,
              UpdateCheck.isDue(last: defaults.object(forKey: "updateLastCheck") as? Date, now: Date(), atLaunch: atLaunch)
        else { then(); return }
        Task { @MainActor in
            await self.fetch(manual: false)
            then()
        }
    }

    func checkNow() {
        guard manual != .checking else { return }
        manual = .checking
        Task { @MainActor in await self.fetch(manual: true) }
    }

    func openDownloadPage() { NSWorkspace.shared.open(UpdateCheck.downloadPage) }

    @MainActor private func fetch(manual asked: Bool) async {
        defaults?.set(Date(), forKey: "updateLastCheck")    // 실패해도 곧바로 다시 묻지 않음
        do {
            let latest = try await UpdateCheck.latestVersion(session: session)
            guard asked || enabled else { return }          // 묻는 사이에 꺼졌으면 버림
            let newer = UpdateCheck.isNewer(latest, than: current)
            available = newer ? latest : nil
            defaults?.set(latest, forKey: "updateLatest")
            if asked { manual = newer ? .newer : .latest }
        } catch {
            if asked { manual = .failed }
        }
    }
}

/// 설정 창의 업데이트 줄: 새 버전이 있으면 안내와 ‘지금 받기’, 없으면 ‘지금 확인’.
struct UpdateCard: View {
    @ObservedObject var updates: Updates

    var body: some View {
        HStack(spacing: 10) {
            if let v = updates.available {
                VStack(alignment: .leading, spacing: 2) {
                    Text(UpdateCheck.headline(v)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accentC)
                    Text(Updates.permissionNote).font(.system(size: 11.5)).foregroundStyle(Theme.ink2C)
                }
                Spacer(minLength: 0)
                toggle
                Button("지금 받기") { updates.openDownloadPage() }.buttonStyle(CapsulePrimaryStyle(height: 30))
            } else {
                toggle
                Spacer(minLength: 0)
                Text(result).font(.system(size: 12)).foregroundStyle(Theme.ink2C)
                Button("지금 확인") { updates.checkNow() }
                    .buttonStyle(CapsuleSecondaryStyle())
                    .disabled(updates.manual == .checking)
            }
        }
        .padding(.horizontal, 18).frame(height: 54)
        .frame(maxWidth: .infinity)
        .glass(.onLight, radius: 20)
    }

    private var toggle: some View {
        Toggle(isOn: Binding(get: { updates.enabled }, set: { updates.setEnabled($0) })) {
            Text("새 버전 확인").font(.system(size: 13)).foregroundStyle(Theme.ink2C)
        }
        .toggleStyle(.switch).controlSize(.mini)
        .help("앱을 켤 때와 하루 한 번 GitHub에 새 버전이 있는지 물어봐요. 글과 키는 보내지 않아요.")
    }

    private var result: String {
        switch updates.manual {
        case .idle, .newer: return ""
        case .checking: return "확인하는 중…"
        case .latest: return "최신이에요"
        case .failed: return "확인 못 했어요"
        }
    }
}

/// 새 버전 안내 창: 화면 오른쪽 위에 작게. 포커스를 가져가지 않아 쓰던 글은 그대로입니다.
/// 같은 버전은 한 번 켠 동안 한 번만 보여 줍니다.
final class UpdateBanner {
    private var window: NSPanel?
    private var shown: Set<String> = []

    func show(_ version: String) {
        guard !shown.contains(version) else { return }
        shown.insert(version)
        close()
        let view = UpdateBannerView(version: version,
                                    get: { [weak self] in self?.close(); Updates.shared.openDownloadPage() },
                                    later: { [weak self] in self?.close() })
        let host = FirstClickHostingView(rootView: view)
        let size = host.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.contentView = host
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        if let area = NSScreen.main?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: area.maxX - size.width - 16, y: area.maxY - size.height - 12))
        }
        p.orderFrontRegardless()
        window = p
    }

    /// 교정 패널이 뜰 때도 부릅니다. 안내가 그 위를 가리지 않게.
    func close() {
        window?.orderOut(nil)
        window = nil
    }
}

/// 다른 앱을 쓰는 중에도 첫 클릭이 바로 버튼에 닿게.
private final class FirstClickHostingView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct UpdateBannerView: View {
    let version: String
    let get: () -> Void
    let later: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                AppIconView(size: 32)
                Text(UpdateCheck.headline(version)).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.inkC)
            }
            Text(Updates.permissionHelp).font(.system(size: 11.5)).foregroundStyle(Theme.ink2C)
                .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer()
                Button("나중에", action: later).buttonStyle(CapsuleSecondaryStyle())
                Button("지금 받기", action: get).buttonStyle(CapsulePrimaryStyle(height: 30))
            }
        }
        .padding(14)
        .frame(width: 320)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Surface.hairline, lineWidth: 1))
        .environment(\.colorScheme, .light)
    }
}

/// 말투 지시문(`TonePack`)을 고르고, GitHub의 새 것을 켤 때와 하루 한 번 받아 둡니다.
/// 순서: 이 맥의 파일 > 받아 둔 것(자동 업데이트가 켜져 있을 때) > 앱에 들어 있는 것.
final class TonePrompts: ObservableObject {
    static let shared = TonePrompts()

    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Ttobak", isDirectory: true)
    /// 직접 고쳐 가며 시험하는 파일. 있으면 이것이 이깁니다.
    static let localFile = folder.appendingPathComponent("tones.json")
    private static let cacheFile = folder.appendingPathComponent("remote-tones.json")

    @Published private(set) var current: TonePack.Choice
    @Published private(set) var autoUpdate: Bool
    /// 지금 받아 둔 것을 받은 때.
    @Published private(set) var fetched: Date?

    private let defaults: UserDefaults?
    private let session = URLSession(configuration: .ephemeral)

    private init() {
        let d = UserDefaults.standard
        defaults = d
        autoUpdate = d.object(forKey: "toneUpdate") as? Bool ?? true
        fetched = d.object(forKey: "tonesFetched") as? Date
        current = TonePack.Choice(pack: .builtIn, origin: .builtIn)
        reload()
    }

    /// 화면 미리보기 전용: 파일도 설정도 읽지 않습니다.
    init(preview: TonePack.Choice, fetched: Date?) {
        defaults = nil
        autoUpdate = true
        current = preview
        self.fetched = fetched
    }

    /// 파일을 다시 읽습니다. 단축키를 누를 때마다 불러서, 고친 파일이 바로 반영됩니다.
    func reload() {
        guard defaults != nil else { return }
        let choice = TonePack.choose(local: Self.read(Self.localFile), remote: Self.read(Self.cacheFile), remoteEnabled: autoUpdate)
        if choice != current { current = choice }
    }

    /// 크기 제한보다 한 바이트만 더 읽습니다. 넘치면 검사에서 걸립니다.
    private static func read(_ url: URL) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: TonePack.maxBytes + 1)) ?? Data()
    }

    func setAutoUpdate(_ on: Bool) {
        autoUpdate = on
        defaults?.set(on, forKey: "toneUpdate")
        reload()
        if on { checkIfDue(atLaunch: true) }
    }

    /// 새 버전 확인과 같은 때에 부릅니다. 실패하면 마지막으로 받은 것을 그대로 씁니다.
    func checkIfDue(atLaunch: Bool) {
        guard autoUpdate, let defaults,
              UpdateCheck.isDue(last: defaults.object(forKey: "tonesLastCheck") as? Date, now: Date(), atLaunch: atLaunch)
        else { return }
        defaults.set(Date(), forKey: "tonesLastCheck")
        Task { @MainActor in
            guard let data = try? await TonePack.download(session: session), self.autoUpdate else { return }
            try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            guard (try? data.write(to: Self.cacheFile, options: .atomic)) != nil else { return }
            self.fetched = Date()
            defaults.set(self.fetched, forKey: "tonesFetched")
            self.reload()
        }
    }

    /// 설정 창에 보여 주는 한 줄.
    var status: String {
        let v = current.pack.version
        if let problem = current.localProblem { return "내 파일(tones.json)을 못 써요: \(problem)" }
        switch current.origin {
        case .local: return "이 맥의 tones.json을 쓰고 있어요 · 버전 \(v)"
        case .remote:
            let when = fetched.map { " · \($0.formatted(.dateTime.month().day().hour().minute().locale(Locale(identifier: "ko_KR")))) 받음" } ?? ""
            return "버전 \(v)\(when)"
        case .builtIn: return "버전 \(v) · 앱에 들어 있는 것"
        }
    }
}
