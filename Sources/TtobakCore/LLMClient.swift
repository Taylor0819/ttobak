import Foundation

/// 제공사. Anthropic만 요청 형식(Messages API)이 다르고, 나머지는 OpenAI 호환 Chat Completions를 씁니다.
/// 다음 단계(README 로드맵): ‘사용자 지정 주소’, Vertex AI, Bedrock.
public enum Provider: String, CaseIterable, Sendable {
    case openai, anthropic, google, xai, openrouter

    /// API 키를 직접 붙여 넣어 쓰는 회사들. OpenRouter는 따로(로그인도 됨).
    public static let direct: [Provider] = [.openai, .anthropic, .google, .xai]

    public var displayName: String {
        switch self {
        case .openai: return "OpenAI"
        case .anthropic: return "Anthropic"
        case .google: return "Google"
        case .xai: return "Grok"
        case .openrouter: return "OpenRouter"
        }
    }

    /// 각 회사 문서의 작고 싼 모델 (2026-12 확인).
    public var defaultModel: String {
        switch self {
        case .openai: return "gpt-6-luna"
        case .anthropic: return "claude-haiku-5-5"
        case .google: return "gemini-3.1-flash-lite"
        case .xai: return "grok-4.3"
        case .openrouter: return "openai/gpt-6-luna"
        }
    }

    public var defaultBase: URL {
        switch self {
        case .openai: return URL(string: "https://api.openai.com/v1")!
        case .anthropic: return URL(string: "https://api.anthropic.com/v1")!
        case .google: return URL(string: "https://generativelanguage.googleapis.com/v1beta/openai")!
        case .xai: return URL(string: "https://api.x.ai/v1")!
        case .openrouter: return URL(string: "https://openrouter.ai/api/v1")!
        }
    }

    /// 키를 만드는 페이지.
    public var keyPage: String {
        switch self {
        case .openai: return "https://platform.openai.com/api-keys"
        case .anthropic: return "https://platform.claude.com/settings/keys"
        case .google: return "https://aistudio.google.com/apikey"
        case .xai: return "https://console.x.ai"
        case .openrouter: return "https://openrouter.ai/settings/keys"
        }
    }

    public var keyPrompt: String {
        switch self {
        case .openai: return "sk-..."
        case .anthropic: return "sk-ant-..."
        case .google: return "AIza..."
        case .xai: return "xai-..."
        case .openrouter: return "sk-or-..."
        }
    }

    /// 추론(생각)을 가장 적게 쓰는 값부터. 모델이 거절하면 다음 값으로 내려갑니다. nil = 아무것도 안 보냄.
    var efforts: [String?] {
        switch self {
        case .openai, .openrouter: return ["none", "minimal", nil]
        case .google: return ["minimal", "low", nil]
        case .xai: return ["none", "low", nil]
        // "off" = 생각 끄기, "small" = 출력 한도가 작은 옛 모델용
        case .anthropic: return ["off", nil, "small"]
        }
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

    /// 답이 출력 한도에서 잘린 경우. 잘린 글을 넣으면 뒷부분이 사라지므로 결과를 버립니다.
    public static let truncated = LLMError("글이 너무 길어서 AI 답이 중간에 잘렸어요. 나눠서 선택한 뒤 다시 눌러 주세요.")
    public static let interrupted = LLMError("답이 중간에 끊겼어요. 다시 눌러 주세요.")
    public static let unknownFormat = LLMError("응답 형식을 알 수 없습니다.")
}

/// 스트리밍 응답을 한 줄씩 읽어 모읍니다 (SSE의 "data:" 줄).
struct StreamAccumulator {
    let provider: Provider
    private(set) var text = ""
    private(set) var finished = false

    init(provider: Provider) { self.provider = provider }

    /// 글이 늘었으면 true.
    mutating func consume(line: String) throws -> Bool {
        guard line.hasPrefix("data:") else { return false }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" { finished = true; return false }
        guard let json = (try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [String: Any] else { return false }
        if let error = json["error"] as? [String: Any] {
            throw LLMError("\(provider.displayName) 오류: \(error["message"] as? String ?? "알 수 없음")")
        }
        var piece = ""
        if provider == .anthropic {
            switch json["type"] as? String {
            case "content_block_delta":
                let delta = json["delta"] as? [String: Any]
                if delta?["type"] as? String == "text_delta" { piece = delta?["text"] as? String ?? "" }
            case "message_delta":
                try check(stop: (json["delta"] as? [String: Any])?["stop_reason"] as? String)
            case "message_stop":
                finished = true
            default: break
            }
        } else if let choice = (json["choices"] as? [[String: Any]])?.first {
            piece = (choice["delta"] as? [String: Any])?["content"] as? String ?? ""
            try check(stop: choice["finish_reason"] as? String)
        }
        text += piece
        return !piece.isEmpty
    }

    private mutating func check(stop: String?) throws {
        guard let stop else { return }
        try LLMClient.checkStop(stop, provider: provider)
        finished = true
    }
}

/// 모델 호출. 추론 모델이면 추론을 끄고(가장 빠르고 쌈), 모델이 그 값을 거절하면 한 단계씩 내려갑니다.
public final class LLMClient: @unchecked Sendable {
    private let session: URLSession
    private let appTitle: String
    private var effortIndex: [String: Int] = [:]
    private let lock = NSLock()

    public init(session: URLSession = .shared, appTitle: String = "Ttobak") {
        self.session = session
        self.appTitle = appTitle
    }

    /// onPartial을 주면 스트리밍으로 받고, 지금까지 받은 글 전체를 그때그때 알려 줍니다.
    public func complete(mode: Mode, text: String, config: ProviderConfig, style: Style = Style(),
                         onPartial: (@Sendable (String) -> Void)? = nil) async throws -> String {
        guard !config.apiKey.isEmpty else { throw LLMError("설정에서 키를 먼저 넣어 주세요.") }
        let memo = "\(config.provider.rawValue)|\(config.model)"
        let efforts = config.provider.efforts
        var i = lock.withLock { effortIndex[memo] ?? 0 }
        while i < efforts.count {
            let request = try makeRequest(mode: mode, text: text, config: config, effort: efforts[i], stream: onPartial != nil, style: style)
            let status: Int
            let data: Data
            do {
                if let onPartial {
                    let (bytes, response) = try await session.bytes(for: request)
                    status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    if (200..<300).contains(status) {
                        lock.withLock { effortIndex[memo] = i }
                        var stream = StreamAccumulator(provider: config.provider)
                        for try await line in bytes.lines {
                            if try stream.consume(line: line) { onPartial(stream.text) }
                        }
                        guard stream.finished else { throw LLMError.interrupted }
                        return stream.text
                    }
                    var body = Data()
                    for try await byte in bytes { body.append(byte) }
                    data = body
                } else {
                    let (body, response) = try await session.data(for: request)
                    status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    data = body
                }
            } catch let e as LLMError {
                throw e
            } catch let e as URLError where e.code == .cancelled {
                throw CancellationError()
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw LLMError("연결하지 못했습니다. 네트워크를 확인해 주세요.")
            }
            let object = try? JSONSerialization.jsonObject(with: data)
            // Google의 호환 주소는 오류를 배열에 담아 보내기도 합니다.
            let json = (object as? [String: Any]) ?? (object as? [[String: Any]])?.first
            if (200..<300).contains(status) {
                lock.withLock { effortIndex[memo] = i }
                return try Self.content(of: json, provider: config.provider)
            }
            let msg = ((json?["error"] as? [String: Any])?["message"] as? String) ?? ""
            if status == 400, i + 1 < efforts.count,
               msg.range(of: "reason|effort|think|max_tokens", options: [.regularExpression, .caseInsensitive]) != nil {
                i += 1
                continue
            }
            throw LLMError(Self.describe(status: status, message: msg, provider: config.provider))
        }
        throw LLMError("이 모델에 맞는 요청 형식을 찾지 못했습니다. 설정에서 모델을 바꿔 보세요.")
    }

    /// 스트리밍이 아닌 응답에서 글 꺼내기.
    static func content(of json: [String: Any]?, provider: Provider) throws -> String {
        if provider == .anthropic {
            guard let blocks = json?["content"] as? [[String: Any]] else { throw LLMError.unknownFormat }
            if let stop = json?["stop_reason"] as? String { try checkStop(stop, provider: provider) }
            return blocks.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }.joined()
        }
        guard let choice = (json?["choices"] as? [[String: Any]])?.first,
              let message = choice["message"] as? [String: Any],
              let content = message["content"] as? String else { throw LLMError.unknownFormat }
        if let stop = choice["finish_reason"] as? String { try checkStop(stop, provider: provider) }
        return content
    }

    static func checkStop(_ stop: String, provider: Provider) throws {
        switch stop {
        case "length", "max_tokens", "model_context_window_exceeded": throw LLMError.truncated
        case "content_filter", "refusal": throw LLMError("\(provider.displayName)가 이 글의 처리를 거절했어요.")
        default: break
        }
    }

    func makeRequest(mode: Mode, text: String, config: ProviderConfig, effort: String?, stream: Bool, style: Style = Style()) throws -> URLRequest {
        let anthropic = config.provider == .anthropic
        var req = URLRequest(url: config.baseURL.appendingPathComponent(anthropic ? "messages" : "chat/completions"))
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["model": config.model]
        if anthropic {
            req.setValue(config.apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            body["system"] = Prompts.system(for: mode, style: style)
            body["messages"] = [["role": "user", "content": Prompts.user(text)]]
            body["max_tokens"] = effort == "small" ? 8192 : 64000
            if effort == "off" { body["thinking"] = ["type": "disabled"] }
        } else {
            req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
            if config.provider == .openrouter {
                req.setValue("https://github.com/Taylor0819/ttobak", forHTTPHeaderField: "HTTP-Referer")
                req.setValue(appTitle, forHTTPHeaderField: "X-Title")
            }
            body["messages"] = [
                ["role": "system", "content": Prompts.system(for: mode, style: style)],
                ["role": "user", "content": Prompts.user(text)],
            ]
            if let effort {
                if config.provider == .openrouter { body["reasoning"] = ["effort": effort, "exclude": true] }
                else { body["reasoning_effort"] = effort }
            }
        }
        if stream { body["stream"] = true }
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
