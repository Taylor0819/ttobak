import AppKit
import CryptoKit
import Network

/// OpenRouter OAuth PKCE. 브라우저에서 로그인하면 이 맥의 localhost 임시 주소로 돌아오고,
/// 받은 code와 verifier를 키로 바꿉니다. 문서: https://openrouter.ai/docs/guides/overview/auth/oauth
final class OpenRouterLogin {
    private var listener: NWListener?
    private var verifier = ""
    private var state = ""
    private var completion: ((Result<String, Error>) -> Void)?
    private var timeout: DispatchWorkItem?

    struct LoginError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static var authBase: URL {
        #if DEBUG
        if let u = ProcessInfo.processInfo.environment["TTOBAK_OPENROUTER_AUTH"].flatMap(URL.init(string:)) { return u }
        #endif
        return URL(string: "https://openrouter.ai/auth")!
    }
    static var keysURL: URL {
        (AppSettings.baseOverride(for: .openrouter) ?? URL(string: "https://openrouter.ai/api/v1")!)
            .appendingPathComponent("auth/keys")
    }

    func start(completion: @escaping (Result<String, Error>) -> Void) {
        cancel()
        self.completion = completion
        verifier = Self.randomToken()
        state = Self.randomToken()
        let challenge = Self.b64url(Data(SHA256.hash(data: Data(verifier.utf8))))

        let params = NWParameters.tcp
        params.requiredInterfaceType = .loopback   // 이 맥 안에서만 받습니다
        do {
            listener = try NWListener(using: params, on: .any)
        } catch {
            return finish(.failure(LoginError(message: "로그인 준비에 실패했어요: \(error.localizedDescription)")))
        }
        listener?.newConnectionHandler = { [weak self] conn in self?.handle(conn) }
        listener?.stateUpdateHandler = { [weak self] st in
            guard let self else { return }
            switch st {
            case .ready:
                guard let port = self.listener?.port?.rawValue else { return }
                var c = URLComponents(url: Self.authBase, resolvingAgainstBaseURL: false)!
                c.queryItems = [
                    URLQueryItem(name: "callback_url", value: "http://localhost:\(port)/callback"),
                    URLQueryItem(name: "code_challenge", value: challenge),
                    URLQueryItem(name: "code_challenge_method", value: "S256"),
                    URLQueryItem(name: "state", value: self.state),
                ]
                DispatchQueue.main.async { NSWorkspace.shared.open(c.url!) }
            case .failed(let e):
                self.finish(.failure(LoginError(message: "로그인 대기 중 오류: \(e.localizedDescription)")))
            default: break
            }
        }
        listener?.start(queue: .main)
        let t = DispatchWorkItem { [weak self] in
            self?.finish(.failure(LoginError(message: "5분 안에 로그인이 끝나지 않아 취소했어요.")))
        }
        timeout = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 300, execute: t)
    }

    func cancel() {
        timeout?.cancel()
        listener?.cancel()
        listener = nil
        completion = nil
    }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: .main)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            guard let self else { return }
            let head = data.flatMap { String(data: $0, encoding: .utf8) }?.components(separatedBy: "\r\n").first ?? ""
            let parts = head.split(separator: " ")
            guard parts.count >= 2, parts[0] == "GET",
                  let comps = URLComponents(string: "http://localhost" + parts[1]), comps.path == "/callback" else {
                Self.respond(conn, status: "404 Not Found", body: "Not found")
                return
            }
            let items = Dictionary((comps.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
            guard let code = items["code"], !code.isEmpty else {
                Self.respond(conn, status: "400 Bad Request", body: Self.page("로그인이 취소되었어요. 이 창을 닫아 주세요."))
                return self.finish(.failure(LoginError(message: "로그인이 취소되었어요.")))
            }
            if let got = items["state"], got != self.state {
                Self.respond(conn, status: "400 Bad Request", body: Self.page("로그인 검증에 실패했어요. 다시 시도해 주세요."))
                return self.finish(.failure(LoginError(message: "로그인 검증(state)에 실패했어요.")))
            }
            Self.respond(conn, status: "200 OK", body: Self.page("OpenRouter 연결을 마무리하고 있어요. 이 창은 닫아도 돼요."))
            self.listener?.cancel()
            self.exchange(code)
        }
    }

    private func exchange(_ code: String) {
        var req = URLRequest(url: Self.keysURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "code": code, "code_verifier": verifier, "code_challenge_method": "S256",
        ])
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            DispatchQueue.main.async {
                if let key = json?["key"] as? String, (200..<300).contains(status) {
                    self?.finish(.success(key))
                } else {
                    let msg = ((json?["error"] as? [String: Any])?["message"] as? String) ?? err?.localizedDescription ?? "오류 \(status)"
                    self?.finish(.failure(LoginError(message: "키 발급 실패: \(msg)")))
                }
            }
        }.resume()
    }

    private func finish(_ r: Result<String, Error>) {
        let c = completion
        cancel()
        c?(r)
    }

    private static func respond(_ conn: NWConnection, status: String, body: String) {
        let bytes = Data(body.utf8)
        let head = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(bytes.count)\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(head.utf8) + bytes, completion: .contentProcessed { _ in conn.cancel() })
    }

    private static func page(_ msg: String) -> String {
        "<!doctype html><meta charset=utf-8><title>\(Brand.name)</title><body style=\"font:16px -apple-system;padding:40px\">\(msg)</body>"
    }

    static func randomToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return b64url(Data(bytes))
    }

    static func b64url(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
