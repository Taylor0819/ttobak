import Foundation
import Security
import TabSpellCore

/// 키는 macOS 키체인(로그인 키체인)에만 저장합니다. 저장소에는 아무것도 남지 않습니다.
enum Keychain {
    /// 저장 위치 이름. 앱 이름이 바뀌어도 그대로 둬야 저장된 키를 잃지 않습니다.
    static let service = "tab-spell"

    static func get(_ account: String) -> String? {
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
        // 자동 테스트 전용: TABSPELL_DEBUG=1이고 가짜 서버 주소가 있을 때만 쓰는 가짜 키.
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
        guard env["TABSPELL_DEBUG"] == "1", baseOverride(for: p) != nil else { return nil }
        return env["TABSPELL_TEST_KEY"]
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

    var onboarded: Bool {
        get { d.bool(forKey: "onboarded") }
        set { d.set(newValue, forKey: "onboarded") }
    }

    /// 테스트용: 환경 변수로 API 주소를 바꿀 수 있습니다(가짜 서버). 평소에는 쓰지 않습니다.
    static func baseOverride(for p: Provider) -> URL? {
        let name = p == .openai ? "TABSPELL_OPENAI_BASE" : "TABSPELL_OPENROUTER_BASE"
        return ProcessInfo.processInfo.environment[name].flatMap(URL.init(string:))
    }

    func config() -> ProviderConfig {
        let p = provider
        return ProviderConfig(provider: p, apiKey: key(for: p), model: model(for: p), baseURL: Self.baseOverride(for: p))
    }
}
