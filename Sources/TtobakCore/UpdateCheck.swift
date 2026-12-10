import Foundation

/// 새 버전 알림: GitHub에 최신 릴리스 번호만 묻고 비교합니다. 저절로 받거나 설치하지는 않습니다.
/// 요청에는 글도, 키도, 사용자를 구분할 값도 싣지 않습니다.
public enum UpdateCheck {
    public static let latestRelease = URL(string: "https://api.github.com/repos/Taylor0819/ttobak/releases/latest")!
    public static let downloadPage = URL(string: "https://ttobak-nine.vercel.app")!
    /// 켤 때는 매번 확인하되, 방금(10분 안에) 확인했으면 건너뜁니다.
    public static let launchGap: TimeInterval = 10 * 60
    /// 켜져 있는 동안의 확인 간격.
    public static let runningInterval: TimeInterval = 24 * 60 * 60

    public struct BadReply: Error {}

    /// "v1.2.0" → [1, 2, 0]. 숫자와 점으로만 된 것이 아니면 nil.
    static func numbers(_ version: String) -> [Int]? {
        var s = Substring(version.trimmingCharacters(in: .whitespaces))
        if s.first == "v" || s.first == "V" { s = s.dropFirst() }
        let fields = s.split(separator: ".", omittingEmptySubsequences: false)
        let parsed = fields.compactMap { f in f.allSatisfy { $0.isASCII && $0.isNumber } ? Int(f) : nil }
        return parsed.count == fields.count ? parsed : nil
    }

    /// 글자가 아니라 버전으로 비교합니다 (1.10 > 1.9, 1.1 == 1.1.0). 읽을 수 없는 번호는 새 버전으로 치지 않습니다.
    public static func isNewer(_ latest: String, than current: String) -> Bool {
        guard var a = numbers(latest), var b = numbers(current) else { return false }
        let n = max(a.count, b.count)
        a += Array(repeating: 0, count: n - a.count)
        b += Array(repeating: 0, count: n - b.count)
        return b.lexicographicallyPrecedes(a)
    }

    /// 저절로 확인할 때가 됐는지. 시계가 뒤로 가서 마지막 확인이 미래라면 다시 확인합니다.
    public static func isDue(last: Date?, now: Date, atLaunch: Bool) -> Bool {
        guard let last else { return true }
        return last > now || now.timeIntervalSince(last) >= (atLaunch ? launchGap : runningInterval)
    }

    /// 업데이트하면 손쉬운 사용 목록에 예전 빌드의 항목이 켜진 채 남는데, 새 빌드에는 적용되지 않습니다.
    /// 그 상황인지: 권한이 없고, 마지막으로 권한이 있던 빌드가 지금과 다름.
    /// 1.2.2까지는 그 빌드를 적어 두지 않았으므로, 적힌 것이 없으면 처음 안내를 끝낸 적이 있는지로 봅니다.
    public static func permissionIsStale(trusted: Bool, lastTrustedBuild: String?, currentBuild: String, onboarded: Bool) -> Bool {
        guard !trusted else { return false }
        return lastTrustedBuild.map { $0 != currentBuild } ?? onboarded
    }

    /// 숫자를 읽었을 때 받침이 없으면(이·사·오·구) "가", 있으면 "이".
    public static func headline(_ version: String) -> String {
        let particle = version.last.map { "2459".contains($0) } == true ? "가" : "이"
        return "새 버전 \(version)\(particle) 있어요"
    }

    /// 최신 릴리스의 버전 번호 ("1.2.0").
    public static func latestVersion(session: URLSession) async throws -> String {
        var request = URLRequest(url: latestRelease, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Ttobak", forHTTPHeaderField: "User-Agent")     // 기본값에는 맥의 시스템 버전이 들어갑니다
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let parts = numbers(tag) else { throw BadReply() }
        return parts.map(String.init).joined(separator: ".")
    }
}
