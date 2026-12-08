import Foundation

/// 제공사. 지금은 둘 다 OpenAI 호환 Chat Completions를 씁니다.
/// 다음 단계(README 로드맵): ‘사용자 지정 주소’는 같은 형식이라 baseURL만 다른 case로 붙고,
/// Vertex AI·Bedrock은 인증과 요청 형식이 달라 makeRequest/응답 해석을 제공사별로 나눠야 합니다.
public enum Provider: String, CaseIterable, Sendable {
    case openai, openrouter

    public var displayName: String { self == .openai ? "OpenAI" : "OpenRouter" }
    /// OpenAI 문서가 비용에 민감한 작업에 권하는 현재 모델 (2026-12 확인).
    public var defaultModel: String { self == .openai ? "gpt-6-luna" : "openai/gpt-6-luna" }
    public var defaultBase: URL {
        URL(string: self == .openai ? "https://api.openai.com/v1" : "https://openrouter.ai/api/v1")!
    }
}

public struct ProviderConfig: Sendable {
    public var provider: Provider
    public var apiKey: String
    public var model: String
    public var baseURL: URL

    public init(provider: Provider, apiKey: String, model: String, baseURL: URL? = nil) {
        self.provider = provider
        self.apiKey = apiKey
        self.model = model.trimmingCharacters(in: .whitespaces).isEmpty ? provider.defaultModel : model
        self.baseURL = baseURL ?? provider.defaultBase
    }
}

public struct LLMError: LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// OpenAI·OpenRouter의 Chat Completions 호출.
/// 추론 모델이면 추론을 끄고(가장 빠르고 쌈), 모델이 그 값을 거절하면 한 단계씩 내려갑니다.
public final class LLMClient: @unchecked Sendable {
    public static let efforts: [String?] = ["none", "minimal", nil]

    private let session: URLSession
    private let appTitle: String
    private var effortIndex: [String: Int] = [:]
    private let lock = NSLock()

    public init(session: URLSession = .shared, appTitle: String = "tab-spell") {
        self.session = session
        self.appTitle = appTitle
    }

    public func complete(mode: Mode, text: String, config: ProviderConfig) async throws -> String {
        guard !config.apiKey.isEmpty else { throw LLMError("설정에서 키를 먼저 넣어 주세요.") }
        let memo = "\(config.provider.rawValue)|\(config.model)"
        var i = lock.withLock { effortIndex[memo] ?? 0 }
        while i < Self.efforts.count {
            let effort = Self.efforts[i]
            let request = try makeRequest(mode: mode, text: text, config: config, effort: effort)
            let (data, response): (Data, URLResponse)
            do {
                (data, response) = try await session.data(for: request)
            } catch let e as URLError where e.code == .cancelled {
                throw CancellationError()
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw LLMError("연결하지 못했습니다. 네트워크를 확인해 주세요.")
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            if (200..<300).contains(status) {
                lock.withLock { effortIndex[memo] = i }
                guard let choices = json?["choices"] as? [[String: Any]],
                      let message = choices.first?["message"] as? [String: Any],
                      let content = message["content"] as? String
                else { throw LLMError("응답 형식을 알 수 없습니다.") }
                return content
            }
            let msg = ((json?["error"] as? [String: Any])?["message"] as? String) ?? ""
            if status == 400, effort != nil,
               msg.range(of: "reason|effort", options: [.regularExpression, .caseInsensitive]) != nil {
                i += 1
                continue
            }
            throw LLMError(Self.describe(status: status, message: msg, provider: config.provider))
        }
        throw LLMError("이 모델에 맞는 요청 형식을 찾지 못했습니다. 설정에서 모델을 바꿔 보세요.")
    }

    func makeRequest(mode: Mode, text: String, config: ProviderConfig, effort: String?) throws -> URLRequest {
        var req = URLRequest(url: config.baseURL.appendingPathComponent("chat/completions"))
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        if config.provider == .openrouter {
            req.setValue("https://github.com/Taylor0819/tab-spell", forHTTPHeaderField: "HTTP-Referer")
            req.setValue(appTitle, forHTTPHeaderField: "X-Title")
        }
        var body: [String: Any] = [
            "model": config.model,
            "messages": [
                ["role": "system", "content": Prompts.system(for: mode)],
                ["role": "user", "content": Prompts.user(text)],
            ],
        ]
        if let effort {
            if config.provider == .openai { body["reasoning_effort"] = effort }
            else { body["reasoning"] = ["effort": effort, "exclude": true] }
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return req
    }

    public static func describe(status: Int, message: String, provider: Provider) -> String {
        let name = provider.displayName
        switch status {
        case 401: return "\(name) 키가 올바르지 않습니다. 설정을 확인해 주세요."
        case 402: return "\(name) 잔액이 부족합니다."
        case 403: return "\(name)에서 요청을 거절했습니다." + (message.isEmpty ? "" : " \(message)")
        case 404: return "모델을 찾지 못했습니다. 설정에서 모델 이름을 확인해 주세요."
        case 429: return "\(name) 요청 한도나 잔액을 확인해 주세요."
        default: return "\(name) 오류 (\(status))" + (message.isEmpty ? "" : ": \(message)")
        }
    }
}
