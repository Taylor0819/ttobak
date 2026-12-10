import Foundation
import Security
import TtobakCore

/// 키는 macOS 키체인(로그인 키체인)에만 저장합니다. 저장소에는 아무것도 남지 않습니다.
enum Keychain {
    /// 저장 위치 이름. 바꾸면 OldName.migrate()에 옮기는 단계를 더해야 저장된 키를 잃지 않습니다.
    static let service = "ttobak"

    static func get(_ account: String, service: String = Keychain.service) -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func set(_ account: String, _ value: String?) -> Bool {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        guard let value, !value.isEmpty else { return true }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        add[kSecAttrLabel as String] = "\(Brand.name) API key"
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func delete(_ account: String, service: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: service,
                       kSecAttrAccount as String: account] as CFDictionary)
    }
}

/// 예전 이름(tab-spell)에서 옮기기. 처음 한 번만: 설정(UserDefaults)과 키체인의 키를 새 이름으로 옮기고 예전 것은 지웁니다.
/// 예전 키체인 항목은 다른 서명의 앱이 만든 것이라, 옮길 키가 있으면 macOS가 한 번 허락을 물을 수 있습니다.
enum OldName {
    static let defaultsDomain = "io.github.tabspell"
    static let keychainService = "tab-spell"
    private static let doneKey = "migratedFromTabSpell"

    static func migrate() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: doneKey) else { return }
        if let old = d.persistentDomain(forName: defaultsDomain) {
            for (k, v) in old where d.object(forKey: k) == nil { d.set(v, forKey: k) }
            d.removePersistentDomain(forName: defaultsDomain)
        }
        for p in [Provider.openai, .openrouter] {
            let account = "\(p.rawValue)-api-key"
            guard let v = Keychain.get(account, service: keychainService) else { continue }
            if Keychain.get(account) == nil {
                guard Keychain.set(account, v) else { continue }     // 못 옮기면 예전 것을 남겨 둡니다
            }
            Keychain.delete(account, service: keychainService)
        }
        d.set(true, forKey: doneKey)
    }
}

/// 비밀이 아닌 설정은 UserDefaults, 키는 키체인.
final class AppSettings {
    static let shared = AppSettings()
    private let d = UserDefaults.standard
    private var keyCache: [Provider: String] = [:]

    var provider: Provider {
        get { Provider(rawValue: d.string(forKey: "provider") ?? "") ?? .openai }
        set { d.set(newValue.rawValue, forKey: "provider") }
    }

    func model(for p: Provider) -> String { d.string(forKey: "\(p.rawValue)Model") ?? "" }
    func setModel(_ m: String, for p: Provider) {
        let t = m.trimmingCharacters(in: .whitespaces)
        t.isEmpty ? d.removeObject(forKey: "\(p.rawValue)Model") : d.set(t, forKey: "\(p.rawValue)Model")
    }

    func key(for p: Provider) -> String {
        // 자동 테스트 전용: TTOBAK_DEBUG=1이고 가짜 서버 주소가 있을 때만 쓰는 가짜 키.
        if let k = Self.testKey(for: p) { return k }
        if let k = keyCache[p] { return k }
        let k = Keychain.get("\(p.rawValue)-api-key") ?? ""
        keyCache[p] = k
        return k
    }
    func setKey(_ k: String, for p: Provider) {
        // 테스트 모드에서는 가짜 키를 실제 키체인에 쓰지 않습니다.
        if Self.testKey(for: p) != nil { return }
        let t = k.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.set("\(p.rawValue)-api-key", t)
        keyCache[p] = t
    }

    private static func testKey(for p: Provider) -> String? {
        let env = ProcessInfo.processInfo.environment
        guard env["TTOBAK_DEBUG"] == "1", baseOverride(for: p) != nil else { return nil }
        return env["TTOBAK_TEST_KEY"]
    }

    var hotKey: HotKeySpec {
        get {
            guard d.object(forKey: "hotkeyKeyCode") != nil else { return .default }
            let spec = HotKeySpec(keyCode: UInt32(d.integer(forKey: "hotkeyKeyCode")),
                                  modifiers: UInt32(d.integer(forKey: "hotkeyModifiers")))
            return spec.isUsable ? spec : .default
        }
        set {
            d.set(Int(newValue.keyCode), forKey: "hotkeyKeyCode")
            d.set(Int(newValue.modifiers), forKey: "hotkeyModifiers")
        }
    }

    /// AI 정제의 기본 말투.
    var tone: Tone {
        get { Tone.stored(d.string(forKey: "tone"), custom: customTone) }
        set { d.set(newValue.rawValue, forKey: "tone") }
    }

    /// ‘내 말투’ 한 줄.
    var customTone: String {
        get { d.string(forKey: "customTone") ?? "" }
        set { d.set(newValue, forKey: "customTone") }
    }

    var onboarded: Bool {
        get { d.bool(forKey: "onboarded") }
        set { d.set(newValue, forKey: "onboarded") }
    }

    /// 가짜 서버로 시험할 때만. 디버그 빌드에만 들어갑니다. 배포용 앱에서는 키가 정해진 회사 주소로만 갑니다.
    static func baseOverride(for p: Provider) -> URL? {
        #if DEBUG
        let name = "TTOBAK_\(p.rawValue.uppercased())_BASE"
        return ProcessInfo.processInfo.environment[name].flatMap(URL.init(string:))
        #else
        return nil
        #endif
    }

    func config() -> ProviderConfig {
        let p = provider
        return ProviderConfig(provider: p, apiKey: key(for: p), model: model(for: p), baseURL: Self.baseOverride(for: p))
    }
}
