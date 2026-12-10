import AppKit
import SwiftUI
import TtobakCore

/// 새 버전이 있는지 하루에 한 번까지 GitHub에 확인합니다. 알려 주기만 하고, 팝업은 띄우지 않습니다.
final class Updates: ObservableObject {
    static let shared = Updates()
    static let permissionNote = "업데이트한 뒤에는 손쉬운 사용 권한을 다시 켜야 해요."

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
            checkIfDue()
        } else {
            available = nil
            defaults?.removeObject(forKey: "updateLatest")
        }
    }

    /// 켤 때와 그 뒤 한 시간마다 부릅니다. 하루가 지났을 때만 실제로 묻고, 실패는 조용히 넘깁니다.
    func checkIfDue() {
        guard enabled, let defaults,
              UpdateCheck.isDue(last: defaults.object(forKey: "updateLastCheck") as? Date, now: Date()) else { return }
        Task { @MainActor in await self.fetch(manual: false) }
    }

    func checkNow() {
        guard manual != .checking else { return }
        manual = .checking
        Task { @MainActor in await self.fetch(manual: true) }
    }

    func openDownloadPage() { NSWorkspace.shared.open(UpdateCheck.downloadPage) }

    @MainActor private func fetch(manual asked: Bool) async {
        defaults?.set(Date(), forKey: "updateLastCheck")    // 실패해도 하루 안에는 저절로 다시 묻지 않음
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
        .help("하루에 한 번 GitHub에 새 버전이 있는지 물어봐요. 글과 키는 보내지 않아요.")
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
