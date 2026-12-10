import Foundation

/// 말투 지시문 묶음. 앱에 하나가 들어 있고, 프로젝트의 GitHub(`prompts/tones.json`)나 이 맥의 파일로 바꿀 수 있습니다.
///
/// 파일이 바꿀 수 있는 것은 회사·친근하게·짧게·썸톡의 말투 지시, 지시문에 넣는 예시, 처음 안내에 보이는 예시뿐입니다.
/// 맞춤법과 기본 말투의 지시문, 안전 규칙(`Prompts.system`), 글을 보내는 주소는 코드에 있고 파일로는 바뀌지 않습니다.
/// 새 말투는 추가할 수 없습니다(화면·단축키·저장된 기본값이 정해진 말투를 전제로 하므로).
public struct TonePack: Equatable, Sendable {
    public struct Example: Codable, Equatable, Sendable {
        public var before: String
        public var after: String
        public init(_ before: String, _ after: String) {
            self.before = before
            self.after = after
        }
    }

    /// 말투 하나. 비운 항목은 앱에 들어 있는 것을 씁니다.
    public struct Entry: Codable, Equatable, Sendable {
        public var instruction: String?
        public var examples: [Example]?
        public var onboarding: Example?
        public init(instruction: String? = nil, examples: [Example]? = nil, onboarding: Example? = nil) {
            self.instruction = instruction
            self.examples = examples
            self.onboarding = onboarding
        }
    }

    public var version: String
    public var tones: [Tone: Entry]

    public static let schema = 1
    /// 파일이 바꿀 수 있는 말투.
    public static let editable: [Tone] = [.work, .friendly, .short, .flirt]
    public static let maxBytes = 32 * 1024
    public static let maxInstruction = 2000
    public static let maxExamples = 6
    public static let maxExampleText = 300
    /// 모든 지시문과 예시를 합친 글자 수.
    public static let maxTotal = 12000

    public func instruction(_ tone: Tone) -> String? { tones[tone]?.instruction ?? Self.builtIn.tones[tone]?.instruction }
    public func examples(_ tone: Tone) -> [Example] { tones[tone]?.examples ?? Self.builtIn.tones[tone]?.examples ?? [] }
    public func onboarding(_ tone: Tone) -> Example? { tones[tone]?.onboarding ?? Self.builtIn.tones[tone]?.onboarding }

    // MARK: 읽기와 검사

    /// 파일을 쓰지 않는 이유. 설정 창에 그대로 보여 줍니다.
    public struct Rejected: Error, Equatable {
        public let reason: String
    }

    private struct File: Codable {
        var schema: Int
        var version: String
        var tones: [String: Entry]
    }

    /// 하나라도 어긋나면 파일 전체를 쓰지 않습니다.
    public static func parse(_ data: Data) throws -> TonePack {
        guard data.count <= maxBytes else { throw Rejected(reason: "파일이 너무 커요 (\(maxBytes / 1024)KB까지)") }
        struct Header: Decodable { var schema: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else {
            throw Rejected(reason: "JSON 형식이 아니거나 schema가 없어요")
        }
        guard header.schema == schema else { throw Rejected(reason: "이 앱이 모르는 형식이에요 (schema \(header.schema))") }
        guard let file = try? JSONDecoder().decode(File.self, from: data) else { throw Rejected(reason: "항목의 형식이 맞지 않아요") }
        guard !file.version.isEmpty, file.version.count <= 40 else { throw Rejected(reason: "version이 비었거나 너무 길어요") }

        var tones: [Tone: Entry] = [:]
        var total = 0
        func check(_ text: String, _ limit: Int, _ name: String) throws {
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Rejected(reason: "\(name)이 비었어요") }
            guard text.count <= limit else { throw Rejected(reason: "\(name)이 너무 길어요 (\(limit)자까지)") }
            // 원문을 감싸는 표시를 흉내 낼 수 없게.
            let lower = text.lowercased()
            guard !lower.contains("<text>"), !lower.contains("</text>") else { throw Rejected(reason: "\(name)에 <text> 표시는 쓸 수 없어요") }
        }
        for (id, entry) in file.tones {
            guard let tone = Tone(rawValue: id), editable.contains(tone) else {
                throw Rejected(reason: "바꿀 수 없는 말투예요: \(id.prefix(20))")
            }
            if let i = entry.instruction {
                try check(i, maxInstruction, "\(id)의 instruction")
                total += i.count
            }
            if let list = entry.examples {
                guard list.count <= maxExamples else { throw Rejected(reason: "\(id)의 예시가 너무 많아요 (\(maxExamples)개까지)") }
                for e in list {
                    try check(e.before, maxExampleText, "\(id)의 예시")
                    try check(e.after, maxExampleText, "\(id)의 예시")
                    total += e.before.count + e.after.count
                }
            }
            if let o = entry.onboarding {
                try check(o.before, maxExampleText, "\(id)의 onboarding")
                try check(o.after, maxExampleText, "\(id)의 onboarding")
            }
            tones[tone] = entry
        }
        guard total <= maxTotal else { throw Rejected(reason: "지시문을 모두 합치면 너무 길어요 (\(maxTotal)자까지)") }
        return TonePack(version: file.version, tones: tones)
    }

    /// `prompts/tones.json`의 모양.
    public func encoded() throws -> Data {
        let file = File(schema: Self.schema, version: version,
                        tones: Dictionary(uniqueKeysWithValues: tones.map { ($0.key.rawValue, $0.value) }))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }

    // MARK: 어느 것을 쓰나

    public enum Origin: Equatable, Sendable { case local, remote, builtIn }

    public struct Choice: Equatable, Sendable {
        public var pack: TonePack
        public var origin: Origin
        /// 이 맥의 파일이 있는데 쓸 수 없을 때의 이유.
        public var localProblem: String?
        public init(pack: TonePack, origin: Origin, localProblem: String? = nil) {
            self.pack = pack
            self.origin = origin
            self.localProblem = localProblem
        }
    }

    /// 이 맥의 파일 > GitHub에서 받은 것(자동 업데이트가 켜져 있을 때) > 앱에 들어 있는 것.
    public static func choose(local: Data?, remote: Data?, remoteEnabled: Bool) -> Choice {
        var problem: String?
        if let local {
            do { return Choice(pack: try parse(local), origin: .local) }
            catch { problem = (error as? Rejected)?.reason ?? "읽을 수 없어요" }
        }
        if remoteEnabled, let remote, let pack = try? parse(remote) {
            return Choice(pack: pack, origin: .remote, localProblem: problem)
        }
        return Choice(pack: builtIn, origin: .builtIn, localProblem: problem)
    }

    // MARK: 받기

    public static let remoteURL = URL(string: "https://raw.githubusercontent.com/Taylor0819/ttobak/main/prompts/tones.json")!

    /// 파일을 받아 검사까지 합니다. 요청에는 글도, 키도, 사용자를 구분할 값도 싣지 않습니다.
    public static func download(session: URLSession) async throws -> Data {
        var request = URLRequest(url: remoteURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("Ttobak", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Rejected(reason: "받지 못했어요") }
        _ = try parse(data)
        return data
    }

    // MARK: 앱에 들어 있는 것

    public static let builtIn = TonePack(version: "2026-12-10.1", tones: [
        .work: Entry(
            instruction: "직장에서 메일이나 메신저로 보내는 정중하고 분명한 존댓말. 반말은 존댓말로 바꾸세요. 비난, 감정 섞인 말, 유행어, 줄임말, ㅋㅋ는 빼고 용건을 정중한 요청이나 안내로 바꾸세요. 어려운 한자어를 늘어놓아 딱딱하게 만들지는 마세요.",
            examples: [
                Example("너진자 왜이렇게 못됐어? 내말 이해못해?? 인성문제잇니?",
                        "제가 말씀드린 내용이 잘 전달되지 않은 것 같아 아쉽습니다. 서로 조금만 배려하면서 다시 한번 이야기 나눌 수 있을까요?"),
                Example("이거 언제줄거야 아직도 안줬잖아",
                        "요청드린 건을 아직 받지 못해 확인차 연락드립니다. 언제쯤 전달해 주실 수 있을까요?"),
                Example("ㅇㅇ 낼 3시 ㄱㄱ", "네, 좋습니다. 내일 3시에 진행하시죠."),
            ],
            onboarding: Example("내일 회의 3시로 바꿀수 있어? 자료가 아직 다 안됐어 미안",
                                "내일 회의를 3시로 변경할 수 있을까요? 자료가 아직 준비되지 않았습니다. 죄송합니다.")),
        .friendly: Entry(
            instruction: "다정하고 편한 말투. 반말이면 반말, 존댓말이면 존댓말을 쓰되, 명령이나 따지는 말은 부드러운 부탁으로 바꾸고 고마움이나 배려가 느껴지는 말을 덧붙이세요.",
            examples: [
                Example("이거 언제줄거야 아직도 안줬잖아", "혹시 그거 언제쯤 줄 수 있어? 아직 못 받아서 살짝 물어봐~ 한 번만 확인해 주라!"),
                Example("회의 자료 확인 부탁드립니다.", "시간 괜찮으실 때 회의 자료 한 번만 봐 주시면 정말 감사할 것 같아요 :)"),
                Example("너 왜 이렇게 내 말을 안들어", "내 말 조금만 더 들어주면 안 될까? 그럼 진짜 고마울 것 같아~"),
            ],
            onboarding: Example("내일 회의 3시로 바꿀수 있어? 자료가 아직 다 안됐어 미안",
                                "혹시 내일 회의 3시로 바꿔 줄 수 있어? 자료가 아직 덜 돼서 그래, 미안하고 고마워~")),
        .short: Entry(
            instruction: "같은 용건을 훨씬 짧게. 인사말, 돌려 말하기, 군말, 반복을 모두 덜고 핵심만 한두 문장으로 쓰세요. 날짜, 시간, 숫자 같은 사실은 빼지 마세요. 반말/존댓말은 그대로 두세요.",
            examples: [
                Example("안녕하세요, 다름이 아니라 혹시 내일 회의 시간을 3시로 바꿀 수 있을지 여쭤보려고 연락드렸습니다.",
                        "내일 회의, 3시로 바꿀 수 있을까요?"),
                Example("내가 지금 가고 있기는 한데 차가 너무 많이 막혀가지고 아마 한 20분 정도는 늦을 것 같아", "차 막혀서 20분쯤 늦어."),
                Example("너 진짜 왜 이렇게 내 말을 이해를 못 하는 거야 도대체", "내 말 왜 이해를 못 해?"),
            ],
            onboarding: Example("내일 회의 3시로 바꿀수 있어? 자료가 아직 다 안됐어 미안", "내일 회의 3시 돼? 자료가 아직이야, 미안.")),
        .flirt: Entry(
            instruction: """
            좋아하는 사람에게 보내는 카톡. 상대가 기분 상하지 않게 최대한 돌려서, 다정하게 말하세요.
            - 날 선 말, 서운한 말, 화난 말은 간접적이고 배려 있는 말로 바꾸세요.
            - "너는 왜 그래"처럼 상대의 잘못을 짚지 말고, "나는 이래서 서운했어"처럼 내 마음으로 말하세요.
            - 따지는 질문과 재촉은 부드러운 물음이나 제안으로 바꿔, 상대가 편하게 대답할 여지를 두세요.
            - 가볍고 따뜻하게, 어울리면 살짝 장난스럽게. ~, ㅎㅎ, ㅠㅠ, 이모지는 한두 개까지.
            - 비꼬거나 은근히 공격하는 말은 쓰지 말고, 욕과 비난은 옮기지 마세요.
            - 상대의 성별을 짐작하는 말(오빠, 누나, 언니, 형 등)은 원문에 없으면 쓰지 마세요.
            - 반말/존댓말은 원문을 따르세요.
            """,
            examples: [
                Example("너진자 왜이렇게 못됐어? 내말 이해못해?? 인성문제잇니?",
                        "내 마음이 잘 전달이 안 된 것 같아서 조금 서운했어 ㅠㅠ 우리 다시 얘기해 볼 수 있을까?"),
                Example("왜 답장안해? 폰 안봐?", "많이 바빴어? 답장 은근 기다렸단 말이야 ㅎㅎ 시간 날 때 톡 줘~"),
                Example("내일 영화 볼거야 말거야 빨리 말해", "내일 영화 같이 보면 좋을 것 같은데, 어때? 편할 때 알려줘 😊"),
            ],
            onboarding: Example("너 진짜 왜 이렇게 못됐어? 내 말 이해 못 해??",
                                "내 마음이 잘 전달이 안 된 것 같아서 조금 서운했어 ㅠㅠ 우리 다시 얘기해 볼 수 있을까?")),
    ])
}
