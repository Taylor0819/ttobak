import AppKit
import SwiftUI
import TabSpellCore

// MARK: - 설정

final class SettingsModel: ObservableObject {
    @Published var provider: Provider
    @Published var openaiKey: String
    @Published var openaiModel: String
    @Published var openrouterKey: String
    @Published var openrouterModel: String
    @Published var hotKey: HotKeySpec
    @Published var recording = false
    @Published var status = ""

    private var monitor: Any?
    private let login = OpenRouterLogin()
    var onHotKeyChange: ((HotKeySpec?) -> Void)?   // nil = 녹화 중이라 잠시 해제

    init() {
        let s = AppSettings.shared
        provider = s.provider
        openaiKey = s.key(for: .openai)
        openaiModel = s.model(for: .openai)
        openrouterKey = s.key(for: .openrouter)
        openrouterModel = s.model(for: .openrouter)
        hotKey = s.hotKey
    }

    func save() {
        let s = AppSettings.shared
        s.provider = provider
        s.setKey(openaiKey, for: .openai)
        s.setModel(openaiModel, for: .openai)
        s.setKey(openrouterKey, for: .openrouter)
        s.setModel(openrouterModel, for: .openrouter)
        status = "저장했어요."
    }

    func startRecording() {
        recording = true
        onHotKeyChange?(nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            if e.keyCode == 53 { self.stopRecording(nil); return nil }            // Esc = 취소
            var mods: UInt32 = 0
            if e.modifierFlags.contains(.command) { mods |= HotKeySpec.cmd }
            if e.modifierFlags.contains(.option) { mods |= HotKeySpec.option }
            if e.modifierFlags.contains(.control) { mods |= HotKeySpec.control }
            if e.modifierFlags.contains(.shift) { mods |= HotKeySpec.shift }
            let spec = HotKeySpec(keyCode: UInt32(e.keyCode), modifiers: mods)
            if spec.isUsable { self.stopRecording(spec) }
            else { self.status = "⌘·⌥·⌃ 중 하나 이상과 함께 눌러 주세요." }
            return nil
        }
    }

    func stopRecording(_ spec: HotKeySpec?) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        if let spec {
            hotKey = spec
            AppSettings.shared.hotKey = spec
            status = "단축키를 \(spec.display)(으)로 바꿨어요."
        }
        onHotKeyChange?(hotKey)
    }

    func signInOpenRouter() {
        status = "브라우저에서 OpenRouter 로그인을 마쳐 주세요…"
        login.start { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let key):
                self.openrouterKey = key
                self.provider = .openrouter
                self.save()
                self.status = "OpenRouter에 연결했어요."
                NSApp.activate(ignoringOtherApps: true)
            case .failure(let e):
                self.status = e.localizedDescription
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Picker("연결", selection: $model.provider) {
                Text("OpenAI API 키").tag(Provider.openai)
                Text("OpenRouter").tag(Provider.openrouter)
            }
            .pickerStyle(.segmented)

            if model.provider == .openai {
                SecureField("OpenAI API 키", text: $model.openaiKey, prompt: Text("sk-..."))
                TextField("모델", text: $model.openaiModel, prompt: Text(Provider.openai.defaultModel))
                Link("platform.openai.com/api-keys에서 키 만들기", destination: URL(string: "https://platform.openai.com/api-keys")!)
                    .font(.caption)
            } else {
                HStack {
                    Button(model.openrouterKey.isEmpty ? "OpenRouter로 로그인" : "다시 로그인") { model.signInOpenRouter() }
                    if !model.openrouterKey.isEmpty {
                        Button("연결 해제") { model.openrouterKey = ""; model.save() }
                    }
                }
                SecureField("또는 키 직접 입력", text: $model.openrouterKey, prompt: Text("sk-or-..."))
                TextField("모델", text: $model.openrouterModel, prompt: Text(Provider.openrouter.defaultModel))
            }

            LabeledContent("단축키") {
                Button(model.recording ? "새 단축키를 누르세요… (Esc 취소)" : model.hotKey.display) {
                    model.recording ? model.stopRecording(nil) : model.startRecording()
                }
            }

            Text("키는 이 맥의 키체인에만 저장됩니다. 단축키를 누를 때만 그 입력창의 글이 위에서 고른 곳으로 전송됩니다.")
                .font(.caption).foregroundStyle(.secondary)

            HStack {
                Text(model.status).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("저장") { model.save() }.keyboardShortcut(.defaultAction)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 400)
    }
}

// MARK: - 처음 안내

struct OnboardingView: View {
    let hotKey: String
    var openSettings: () -> Void
    var finish: () -> Void
    @State private var trusted = AXIsProcessTrusted()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("tab-spell 시작하기").font(.title2.bold())

            section("어떻게 쓰나요",
                    "아무 앱의 입력창에서 \(hotKey)를 누르면 그 입력창의 글(선택한 부분이 있으면 그 부분만)을 읽어 바로 아래에 맞춤법·띄어쓰기 교정본을 띄웁니다. 한 번 더 누르면 AI 정제본, 또 누르면 다시 교정본. Tab은 보이는 쪽을 반영하고 Esc는 닫습니다.")

            section("손쉬운 사용 권한이 필요해요",
                    "다른 앱의 입력창 글을 읽고 고친 글을 넣으려면 macOS의 ‘손쉬운 사용’ 권한이 있어야 합니다. 단축키를 누를 때만 읽고, 비밀번호 칸이나 보안 입력 중에는 읽지 않습니다.")
            HStack {
                Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(trusted ? .green : .orange)
                Text(trusted ? "권한이 켜져 있어요." : "아직 꺼져 있어요.")
                Spacer()
                if !trusted {
                    Button("권한 설정 열기") { Permission.request() }
                }
            }

            section("글이 어디로 가나요",
                    "단축키를 누를 때마다 그 글이 설정에서 고른 곳(OpenAI 또는 OpenRouter)으로 전송되어 교정됩니다. 그 밖의 서버는 거치지 않습니다. 키는 이 맥의 키체인에만 저장됩니다.")

            HStack {
                Button("연결 설정…") { openSettings() }
                Spacer()
                Button("시작하기") { finish() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
        .onReceive(timer) { _ in trusted = AXIsProcessTrusted() }
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(body).fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
        }
    }
}

enum Permission {
    /// 시스템 안내 창을 띄워 목록에 tab-spell을 올리고, 설정 화면을 엽니다. 켜는 것은 사용자가 합니다.
    static func request() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
