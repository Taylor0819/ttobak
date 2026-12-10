import Foundation

/// 모델 고르기용 목록. OpenRouter는 공개 목록(키 불필요)을, 나머지는 넣은 키로 각 회사의 모델 목록을 받아 옵니다.
/// 회사마다 짧은 추천 목록(가격 포함)이 있고, 모델 id를 직접 넣을 수도 있습니다.
public struct ModelInfo: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    /// 100만 토큰당 달러. 알 수 없으면 nil.
    public let inputPerMillion: Double?
    public let outputPerMillion: Double?
    public let note: String?

    public init(id: String, name: String, inputPerMillion: Double?, outputPerMillion: Double?, note: String? = nil) {
        self.id = id; self.name = name
        self.inputPerMillion = inputPerMillion; self.outputPerMillion = outputPerMillion
        self.note = note
    }

    public var isFree: Bool { id.hasSuffix(":free") || (inputPerMillion == 0 && outputPerMillion == 0) }

    /// "무료" 또는 "입력 $0.1 · 출력 $0.5 /100만 토큰"
    public var priceText: String {
        if isFree { return "무료" }
        guard let i = inputPerMillion, let o = outputPerMillion else { return "가격 정보 없음" }
        return "입력 \(Self.money(i)) · 출력 \(Self.money(o)) /100만 토큰"
    }

    static func money(_ v: Double) -> String {
        if v >= 10 { return String(format: "$%.0f", v) }
        var s = String(format: "$%.3f", v)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
}

public enum ModelCatalog {
    /// OpenAI: 가격표(developers.openai.com/api/docs/pricing, 2026-12 확인)의 작고 싼 모델.
    public static let openAIRecommended: [ModelInfo] = [
        ModelInfo(id: "gpt-6-luna", name: "GPT-6 Luna", inputPerMillion: 0.10, outputPerMillion: 0.50, note: "기본값 · 가장 쌈"),
        ModelInfo(id: "gpt-5.4-nano", name: "GPT-5.4 nano", inputPerMillion: 0.20, outputPerMillion: 1.25),
        ModelInfo(id: "gpt-5.6-luna", name: "GPT-5.6 Luna", inputPerMillion: 0.20, outputPerMillion: 1.20),
        ModelInfo(id: "gpt-5.4-mini", name: "GPT-5.4 mini", inputPerMillion: 0.75, outputPerMillion: 4.50, note: "더 정확, 더 비쌈"),
    ]

    /// 가격은 각 회사 가격표 기준 (2026-12 확인). xAI의 긴 입력 할증, Google의 무료 구간은 note로만.
    public static let anthropicRecommended: [ModelInfo] = [
        ModelInfo(id: "claude-haiku-5-5", name: "Claude Haiku 5.5", inputPerMillion: 0.10, outputPerMillion: 0.50, note: "기본값 · 가장 쌈"),
        ModelInfo(id: "claude-sonnet-5-5", name: "Claude Sonnet 5.5", inputPerMillion: 2, outputPerMillion: 10, note: "더 정확, 더 비쌈"),
        ModelInfo(id: "claude-opus-5-5", name: "Claude Opus 5.5", inputPerMillion: 4, outputPerMillion: 20),
    ]
    public static let googleRecommended: [ModelInfo] = [
        ModelInfo(id: "gemini-3.1-flash-lite", name: "Gemini 3.1 Flash-Lite", inputPerMillion: 0.25, outputPerMillion: 1.50, note: "기본값 · 무료 구간 있음"),
        ModelInfo(id: "gemini-3.5-flash-lite", name: "Gemini 3.5 Flash-Lite", inputPerMillion: 0.30, outputPerMillion: 2.50),
        ModelInfo(id: "gemini-3.8-flash", name: "Gemini 3.8 Flash", inputPerMillion: 0.75, outputPerMillion: 3.75, note: "더 정확"),
    ]
    public static let xaiRecommended: [ModelInfo] = [
        ModelInfo(id: "grok-4.3", name: "Grok 4.3", inputPerMillion: 1.25, outputPerMillion: 2.50, note: "기본값"),
        ModelInfo(id: "grok-4.7", name: "Grok 4.7", inputPerMillion: 2, outputPerMillion: 6, note: "더 정확, 더 느림"),
    ]

    /// 키로 쓰는 회사의 추천 목록. OpenRouter는 openRouterRecommended(from:)를 씁니다.
    public static func recommended(for p: Provider) -> [ModelInfo] {
        switch p {
        case .openai: return openAIRecommended
        case .anthropic: return anthropicRecommended
        case .google: return googleRecommended
        case .xai: return xaiRecommended
        case .openrouter: return []
        }
    }

    /// 글을 고치는 데 못 쓰는 모델(그림·소리·임베딩 등)의 id에 들어가는 낱말.
    private static let notText = ["embed", "tts", "whisper", "transcribe", "audio", "realtime", "image", "imagine", "dall-e",
                                  "sora", "veo", "video", "voice", "moderation", "search", "live", "aqa", "lyria", "robotics",
                                  "computer-use", "davinci", "babbage", "instruct", "multi-agent"]

    /// 각 회사의 GET /models 응답 → 글 모델 목록. 가격은 추천 목록에 있는 것만 압니다.
    public static func parseList(_ data: Data, provider: Provider) throws -> [ModelInfo] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["data"] as? [[String: Any]] else { throw LLMError("모델 목록 형식을 알 수 없습니다.") }
        let known = recommended(for: provider)
        return items.compactMap { m -> ModelInfo? in
            guard var id = m["id"] as? String else { return nil }
            if id.hasPrefix("models/") { id.removeFirst("models/".count) }        // Google
            let lower = id.lowercased()
            if notText.contains(where: { lower.contains($0) }) { return nil }
            let k = known.first { $0.id == id }
            return ModelInfo(id: id, name: k?.name ?? (m["display_name"] as? String) ?? id,
                             inputPerMillion: k?.inputPerMillion, outputPerMillion: k?.outputPerMillion, note: k?.note)
        }
        .sorted { $0.id < $1.id }
    }

    /// 그 키로 부를 수 있는 모델 목록.
    public static func fetch(provider: Provider, apiKey: String, baseURL: URL? = nil, session: URLSession = .shared) async throws -> [ModelInfo] {
        if provider == .openrouter { return try await fetchOpenRouter(session: session) }
        var url = (baseURL ?? provider.defaultBase).appendingPathComponent("models")
        if provider == .anthropic { url.append(queryItems: [URLQueryItem(name: "limit", value: "1000")]) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        if provider == .anthropic {
            req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        } else {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw LLMError(LLMClient.describe(status: status, message: "", provider: provider)) }
        return try parseList(data, provider: provider)
    }

    /// OpenRouter 맨 위 추천. 목록을 받아오면 실제 이름·가격으로 바꾸고, 목록에 없는 것은 뺍니다.
    public static let openRouterRecommendedIDs: [(id: String, note: String)] = [
        ("openai/gpt-6-luna", "기본값 · 가장 쌈"),
        ("openai/gpt-5.4-nano", ""),
        ("google/gemma-4-31b-it:free", "무료 · 한국어 품질 미검증"),
    ]

    public static let openRouterModelsURL = URL(string: "https://openrouter.ai/api/v1/models")!

    /// /api/v1/models 응답 해석. pricing.prompt / pricing.completion은 토큰당 달러(문자열).
    public static func parseOpenRouter(_ data: Data) throws -> [ModelInfo] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["data"] as? [[String: Any]] else { throw LLMError("모델 목록 형식을 알 수 없습니다.") }
        return items.compactMap { m -> ModelInfo? in
            guard let id = m["id"] as? String else { return nil }
            let pricing = m["pricing"] as? [String: Any]
            func perMillion(_ key: String) -> Double? {
                let v = pricing?[key]
                let d = (v as? String).flatMap(Double.init) ?? (v as? Double)
                return d.map { ($0 * 1_000_000 * 1000).rounded() / 1000 }
            }
            let info = ModelInfo(id: id, name: (m["name"] as? String) ?? id,
                                 inputPerMillion: perMillion("prompt"), outputPerMillion: perMillion("completion"))
            // 음수 가격(요금이 정해지지 않은 라우터 모델 표시)은 고르기 목록에서 뺍니다.
            if (info.inputPerMillion ?? 0) < 0 || (info.outputPerMillion ?? 0) < 0 { return nil }
            return info
        }
        .sorted { $0.id < $1.id }
    }

    public static func fetchOpenRouter(session: URLSession = .shared) async throws -> [ModelInfo] {
        var req = URLRequest(url: openRouterModelsURL)
        req.timeoutInterval = 20
        let (data, resp) = try await session.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw LLMError("모델 목록을 받지 못했습니다.") }
        return try parseOpenRouter(data)
    }

    /// 추천 목록: 받아온 목록에 있는 것만, 실제 이름·가격으로.
    public static func openRouterRecommended(from all: [ModelInfo]) -> [ModelInfo] {
        openRouterRecommendedIDs.compactMap { rec in
            all.first { $0.id == rec.id }.map {
                ModelInfo(id: $0.id, name: $0.name, inputPerMillion: $0.inputPerMillion,
                          outputPerMillion: $0.outputPerMillion, note: rec.note.isEmpty ? nil : rec.note)
            }
        }
    }

    /// 검색: id와 이름에 모든 낱말이 들어 있으면 통과. 대소문자 무시.
    public static func filter(_ models: [ModelInfo], query: String, freeOnly: Bool) -> [ModelInfo] {
        let words = query.lowercased().split(separator: " ")
        return models.filter { m in
            if freeOnly && !m.isFree { return false }
            let hay = (m.id + " " + m.name).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
    }
}
