import XCTest
@testable import TabSpellCore

final class DiffTests: XCTestCase {
    func testSpacingAndSpelling() {
        let ops = Diff.compute("안녕 하세요. 좋내요", "안녕하세요. 좋네요")
        XCTAssertEqual(ops, [.equal("안녕"), .delete(" "), .equal("하세요. 좋"), .delete("내"), .insert("네"), .equal("요")])
        XCTAssertEqual(Diff.changeCount(ops), 2)
    }
    func testIdentical() {
        XCTAssertEqual(Diff.compute("같아요", "같아요"), [.equal("같아요")])
        XCTAssertEqual(Diff.changeCount(Diff.compute("같아요", "같아요")), 0)
    }
    func testEmojiStaysWhole() {
        let ops = Diff.compute("좋아요👍", "좋아요 👍")
        XCTAssertEqual(ops, [.equal("좋아요"), .insert(" "), .equal("👍")])
    }
}

final class CleanTests: XCTestCase {
    func testStripsFenceAndTags() throws {
        XCTAssertEqual(try Prompts.clean(source: "안녕 하세요", output: "```\n안녕하세요\n```", mode: .correct), "안녕하세요")
        XCTAssertEqual(try Prompts.clean(source: "안녕 하세요", output: "<text>\n안녕하세요\n</text>", mode: .correct), "안녕하세요")
    }
    func testKeepsSourceEdgeWhitespace() throws {
        XCTAssertEqual(try Prompts.clean(source: "  할수 있다\n", output: "할 수 있다", mode: .correct), "  할 수 있다\n")
    }
    func testRejectsLineBreakChangeInCorrectMode() {
        XCTAssertThrowsError(try Prompts.clean(source: "첫 줄\n둘째 줄", output: "첫 줄 둘째 줄", mode: .correct)) {
            XCTAssertEqual($0 as? Prompts.CleanError, .lineBreaksChanged)
        }
        XCTAssertNoThrow(try Prompts.clean(source: "첫 줄\n둘째 줄", output: "첫 줄과 둘째 줄", mode: .refine))
    }
    func testRejectsEmpty() {
        XCTAssertThrowsError(try Prompts.clean(source: "글", output: "  ", mode: .correct))
    }
}

final class HotKeyTests: XCTestCase {
    func testPartsAndClash() {
        XCTAssertEqual(HotKeySpec.default.parts, ["⌃", "⌥", "K"])
        XCTAssertNil(HotKeySpec.default.clash)
        XCTAssertEqual(HotKeySpec(keyCode: 49, modifiers: HotKeySpec.cmd).clash, "Spotlight 검색")
        XCTAssertEqual(HotKeySpec(keyCode: 49, modifiers: HotKeySpec.control).clash, "입력 소스(한/영) 전환")
        XCTAssertNil(HotKeySpec(keyCode: 49, modifiers: HotKeySpec.cmd | HotKeySpec.shift | HotKeySpec.option).clash)
    }

    func testDefault() {
        XCTAssertEqual(HotKeySpec.default.display, "⌃⌥K")
        XCTAssertTrue(HotKeySpec.default.isUsable)
        XCTAssertFalse(HotKeySpec(keyCode: 40, modifiers: HotKeySpec.shift).isUsable)
    }
}

/// 네트워크 대신 응답을 흉내 내는 URLProtocol.
final class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, [String: Any]))?
    nonisolated(unsafe) static var seen: [(URLRequest, [String: Any])] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var body = [String: Any]()
        if let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
            while stream.hasBytesAvailable { let n = stream.read(buf, maxLength: 4096); if n <= 0 { break }; data.append(buf, count: n) }
            buf.deallocate(); stream.close()
            body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        }
        Self.seen.append((request, body))
        let (status, json) = Self.handler!(request)
        let resp = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: json))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class LLMClientTests: XCTestCase {
    var client: LLMClient!

    override func setUp() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MockURLProtocol.self]
        client = LLMClient(session: URLSession(configuration: cfg))
        MockURLProtocol.seen = []
    }

    static func reply(_ text: String) -> [String: Any] { ["choices": [["message": ["content": text]]]] }

    func testOpenAIRequestShape() async throws {
        MockURLProtocol.handler = { _ in (200, Self.reply("할 수 있다")) }
        let out = try await client.complete(mode: .correct, text: "할수 있다",
                                            config: ProviderConfig(provider: .openai, apiKey: "sk-test", model: ""))
        XCTAssertEqual(out, "할 수 있다")
        let (req, body) = MockURLProtocol.seen[0]
        XCTAssertEqual(req.url?.absoluteString, "https://api.openai.com/v1/chat/completions")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test")
        XCTAssertEqual(body["model"] as? String, "gpt-6-luna")
        XCTAssertEqual(body["reasoning_effort"] as? String, "none")
        let msgs = body["messages"] as! [[String: String]]
        XCTAssertEqual(msgs[0]["content"], Prompts.correct)
        XCTAssertEqual(msgs[1]["content"], "<text>\n할수 있다\n</text>")
    }

    func testOpenRouterRequestShape() async throws {
        MockURLProtocol.handler = { _ in (200, Self.reply("ok")) }
        _ = try await client.complete(mode: .refine, text: "글", config: ProviderConfig(provider: .openrouter, apiKey: "sk-or", model: ""))
        let (req, body) = MockURLProtocol.seen[0]
        XCTAssertEqual(req.url?.absoluteString, "https://openrouter.ai/api/v1/chat/completions")
        XCTAssertEqual(req.value(forHTTPHeaderField: "X-Title"), "tab-spell")
        XCTAssertEqual(body["model"] as? String, "openai/gpt-6-luna")
        XCTAssertEqual((body["reasoning"] as? [String: Any])?["effort"] as? String, "none")
        XCTAssertEqual((body["messages"] as! [[String: String]])[0]["content"], Prompts.refine)
    }

    func testEffortFallback() async throws {
        MockURLProtocol.handler = { _ in
            let seen = MockURLProtocol.seen.last!.1
            if seen["reasoning_effort"] != nil { return (400, ["error": ["message": "Unsupported value for reasoning_effort"]]) }
            return (200, Self.reply("done"))
        }
        let out = try await client.complete(mode: .correct, text: "x", config: ProviderConfig(provider: .openai, apiKey: "k", model: "gpt-4o-mini"))
        XCTAssertEqual(out, "done")
        XCTAssertEqual(MockURLProtocol.seen.map { $0.1["reasoning_effort"] as? String }, ["none", "minimal", nil])
    }

    func testUnauthorizedMessage() async {
        MockURLProtocol.handler = { _ in (401, ["error": ["message": "bad key"]]) }
        do {
            _ = try await client.complete(mode: .correct, text: "x", config: ProviderConfig(provider: .openai, apiKey: "k", model: ""))
            XCTFail("expected error")
        } catch {
            XCTAssertEqual((error as? LLMError)?.message, "OpenAI 키가 올바르지 않습니다. 설정을 확인해 주세요.")
        }
    }

    func testMissingKey() async {
        do {
            _ = try await client.complete(mode: .correct, text: "x", config: ProviderConfig(provider: .openai, apiKey: "", model: ""))
            XCTFail("expected error")
        } catch {
            XCTAssertNotNil(error as? LLMError)
            XCTAssertTrue(MockURLProtocol.seen.isEmpty)
        }
    }
}

final class ModelCatalogTests: XCTestCase {
    let fixture = """
    {"data":[
      {"id":"openai/gpt-6-luna","name":"OpenAI: GPT-6 Luna","pricing":{"prompt":"0.0000001","completion":"0.0000005"}},
      {"id":"google/gemma-4-31b-it:free","name":"Google: Gemma 4 31B (free)","pricing":{"prompt":"0","completion":"0"}},
      {"id":"openrouter/auto","name":"Auto Router","pricing":{"prompt":"-1","completion":"-1"}},
      {"id":"acme/zero","name":"Acme Zero","pricing":{"prompt":"0","completion":"0"}}
    ]}
    """.data(using: .utf8)!

    func testParseAndPrice() throws {
        let all = try ModelCatalog.parseOpenRouter(fixture)
        XCTAssertEqual(all.map(\.id), ["acme/zero", "google/gemma-4-31b-it:free", "openai/gpt-6-luna"]) // 음수 가격 제외, 정렬
        let luna = all.first { $0.id == "openai/gpt-6-luna" }!
        XCTAssertEqual(luna.inputPerMillion, 0.1)
        XCTAssertEqual(luna.outputPerMillion, 0.5)
        XCTAssertEqual(luna.priceText, "입력 $0.1 · 출력 $0.5 /100만 토큰")
        XCTAssertTrue(all.first { $0.id.hasSuffix(":free") }!.isFree)
        XCTAssertEqual(all.first { $0.id == "acme/zero" }!.priceText, "무료")
    }

    func testRecommendedKeepsOnlyListedModels() throws {
        let rec = ModelCatalog.openRouterRecommended(from: try ModelCatalog.parseOpenRouter(fixture))
        XCTAssertEqual(rec.map(\.id), ["openai/gpt-6-luna", "google/gemma-4-31b-it:free"]) // gpt-5.4-nano는 목록에 없어 빠짐
        XCTAssertEqual(rec.first?.note, "기본값 · 가장 쌈")
    }

    func testFilter() throws {
        let all = try ModelCatalog.parseOpenRouter(fixture)
        XCTAssertEqual(ModelCatalog.filter(all, query: "", freeOnly: true).map(\.id), ["acme/zero", "google/gemma-4-31b-it:free"])
        XCTAssertEqual(ModelCatalog.filter(all, query: "GEMMA free", freeOnly: false).map(\.id), ["google/gemma-4-31b-it:free"])
        XCTAssertEqual(ModelCatalog.filter(all, query: "luna", freeOnly: true), [])
    }

    func testOpenAICuratedDefaultFirst() {
        XCTAssertEqual(ModelCatalog.openAIRecommended.first?.id, Provider.openai.defaultModel)
        XCTAssertEqual(ModelCatalog.openAIRecommended.first?.priceText, "입력 $0.1 · 출력 $0.5 /100만 토큰")
    }
}
