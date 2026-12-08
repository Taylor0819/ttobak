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
    @Published var check: KeyCheck = .unchecked
    @Published var onboardingStep = 0

    enum KeyCheck: Equatable {
        case unchecked, checking, ok, failed(String)
    }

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

    /// 저장한 뒤 아주 짧은 글 하나로 실제 요청을 보내 봅니다 (몇 토큰).
    func checkKey() {
        save()
        let config = AppSettings.shared.config()
        guard !config.apiKey.isEmpty else { check = .failed("키를 먼저 넣어 주세요."); return }
        check = .checking
        Task { @MainActor in
            do {
                _ = try await LLMClient(appTitle: Brand.name).complete(mode: .correct, text: "확인", config: config)
                self.check = .ok
            } catch {
                self.check = .failed(error.localizedDescription)
            }
        }
    }

    var hasKey: Bool { !(provider == .openai ? openaiKey : openrouterKey).trimmingCharacters(in: .whitespaces).isEmpty }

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
                self.check = .unchecked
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
                LabeledContent("모델") { ModelPickerField(provider: .openai, modelID: $model.openaiModel) }
                SensitiveNote(provider: .openai)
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
                LabeledContent("모델") { ModelPickerField(provider: .openrouter, modelID: $model.openrouterModel) }
                SensitiveNote(provider: .openrouter)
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
        .frame(width: Theme.settingsSize.width, height: Theme.settingsSize.height)
    }
}

// MARK: - 처음 안내 (5단계)

struct OnboardingView: View {
    @ObservedObject var model: SettingsModel
    private var step: Int { model.onboardingStep }
    var finish: (_ complete: Bool) -> Void
    @State private var trusted = AXIsProcessTrusted()
    @State private var tryText = "안녕 하세요. 오늘 날씨가 좋내요."
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private let titles = ["사용 방법", "손쉬운 사용 권한", "모델 연결", "보안", "써 보기"]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<titles.count, id: \.self) { i in
                    Capsule().fill(i <= step ? Color.accentColor : Color.secondary.opacity(0.25))
                        .frame(height: 4)
                }
            }
            .padding(.bottom, 14)
            Text("\(step + 1)/\(titles.count) · \(titles[step])").font(.caption).foregroundStyle(.secondary)
            Group {
                switch step {
                case 0: usage
                case 1: permission
                case 2: connect
                case 3: security
                default: done
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.top, 8)

            HStack {
                if step > 0 { Button("이전") { model.onboardingStep -= 1 } }
                Spacer()
                if step < titles.count - 1 {
                    Button("다음") { model.onboardingStep += 1 }.keyboardShortcut(.defaultAction)
                } else {
                    Button(allGood ? "시작하기" : "나중에 마저 하기") { finish(allGood) }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(Theme.windowPadding)
        .frame(width: Theme.onboardingSize.width, height: Theme.onboardingSize.height)
        .onReceive(timer) { _ in trusted = AXIsProcessTrusted() }
    }

    private var allGood: Bool { trusted && model.check == .ok }

    // 1. 사용 방법
    private var usage: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(Brand.name)은 어느 앱의 입력창에서든 맞춤법·띄어쓰기를 고쳐 줍니다.").font(.title3.bold())
                .fixedSize(horizontal: false, vertical: true)
            row("1", "글을 쓰다가 \(model.hotKey.display)를 누르면, 그 입력창의 글(선택한 부분이 있으면 그 부분만)을 읽어 바로 아래에 맞춤법 교정본을 띄워요.")
            row("2", "한 번 더 누르면 같은 자리에 AI 정제본(더 매끄럽게 다듬은 글)이 떠요. 또 누르면 교정본으로 돌아가요.")
            row("3", "Tab을 누르면 지금 보이는 쪽이 입력창에 들어가고, Esc를 누르면 닫혀요.")
            HStack {
                Text("단축키")
                Button(model.recording ? "새 단축키를 누르세요… (Esc 취소)" : model.hotKey.display) {
                    model.recording ? model.stopRecording(nil) : model.startRecording()
                }
                Text("눌러서 바꿀 수 있어요").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.top, 4)
        }
    }

    // 2. 권한
    private var permission: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("다른 앱의 입력창을 읽고 고친 글을 넣으려면 macOS의 ‘손쉬운 사용’ 권한이 필요해요.")
                .fixedSize(horizontal: false, vertical: true)
            Text("단축키를 누를 때만 읽어요. 비밀번호 칸이나 보안 입력 중에는 읽지 않아요.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            status(trusted, ok: "권한이 켜져 있어요.", bad: "아직 꺼져 있어요.")
            if !trusted {
                Button("권한 설정 열기") { Permission.request() }
                Text("시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용에서 \(Brand.name)을 켜 주세요. 켜면 여기가 바로 초록색으로 바뀌어요.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // 3. 모델 연결
    private var connect: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $model.provider) {
                Text("OpenAI API 키").tag(Provider.openai)
                Text("OpenRouter").tag(Provider.openrouter)
            }
            .pickerStyle(.segmented).labelsHidden()
            .onChange(of: model.provider) { _, _ in model.check = .unchecked }

            if model.provider == .openai {
                SecureField("sk-...", text: $model.openaiKey)
                    .onChange(of: model.openaiKey) { _, _ in model.check = .unchecked }
                Link("키 만들기: platform.openai.com/api-keys", destination: URL(string: "https://platform.openai.com/api-keys")!)
                    .font(.caption)
                Text("API는 ChatGPT 구독과 따로 결제돼요. 결제 수단이나 크레딧이 있어야 해요.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                HStack {
                    Button(model.openrouterKey.isEmpty ? "OpenRouter로 로그인" : "다시 로그인") { model.signInOpenRouter() }
                    Text("브라우저에서 로그인하면 키가 자동으로 들어와요.").font(.caption).foregroundStyle(.secondary)
                }
                SecureField("또는 키 붙여 넣기 (sk-or-...)", text: $model.openrouterKey)
                    .onChange(of: model.openrouterKey) { _, _ in model.check = .unchecked }
                Link("키 만들기: openrouter.ai/settings/keys", destination: URL(string: "https://openrouter.ai/settings/keys")!)
                    .font(.caption)
            }
            HStack(alignment: .firstTextBaseline) {
                Text("모델").frame(width: 34, alignment: .leading)
                if model.provider == .openai {
                    ModelPickerField(provider: .openai, modelID: $model.openaiModel)
                } else {
                    ModelPickerField(provider: .openrouter, modelID: $model.openrouterModel)
                }
            }
            .onChange(of: model.openaiModel) { _, _ in model.check = .unchecked }
            .onChange(of: model.openrouterModel) { _, _ in model.check = .unchecked }
            SensitiveNote(provider: model.provider)
            HStack {
                Button("키 확인") { model.checkKey() }.disabled(!model.hasKey || model.check == .checking)
                switch model.check {
                case .unchecked: Text("짧은 글 하나로 실제 요청을 보내 봐요.").font(.caption).foregroundStyle(.secondary)
                case .checking: ProgressView().controlSize(.small)
                case .ok: Label("연결됐어요.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .failed(let m): Label(m, systemImage: "xmark.octagon.fill").foregroundStyle(.red).font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !model.status.isEmpty { Text(model.status).font(.caption).foregroundStyle(.secondary) }
        }
    }

    // 4. 보안
    private var security: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("키와 글은 이렇게 다뤄져요").font(.title3.bold())
            row("🔑", "API 키는 이 맥의 키체인에만 저장돼요. 다른 곳에 보관하거나 보내지 않아요.")
            row("⌨️", "단축키를 누를 때만 그 입력창의 글을 읽어요. 평소 타이핑은 읽지도 보내지도 않아요.")
            row("➡️", "읽은 글은 이 맥에서 고른 곳(\(model.provider.displayName))으로 바로 가요. 그 밖의 서버는 거치지 않아요.")
            row("🙈", "\(Brand.name) 서버는 없어요. 앱을 만든 사람은 키도 글도 볼 수 없어요.")
            row("🔒", "비밀번호 칸과 보안 입력 중에는 읽지 않아요.")
            VStack(alignment: .leading, spacing: 6) {
                Label(DataNotice.sendLine(model.provider), systemImage: "exclamationmark.shield")
                    .foregroundStyle(.orange)
                Text(DataNotice.policyLine(model.provider)).font(.caption).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.08)))
        }
    }

    // 5. 써 보기
    private var done: some View {
        VStack(alignment: .leading, spacing: 10) {
            status(trusted, ok: "손쉬운 사용 권한: 켜짐", bad: "손쉬운 사용 권한이 꺼져 있어요 → 2단계")
            status(model.check == .ok, ok: "모델 연결: 확인됨",
                   bad: model.check == .unchecked ? "모델 연결을 아직 확인하지 않았어요 → 3단계" : "모델 연결이 안 돼요 → 3단계")
            Text("아래 칸을 클릭하고 \(model.hotKey.display)를 눌러 보세요.").padding(.top, 6)
            TextEditor(text: $tryText)
                .font(.system(size: 14))
                .frame(height: 90)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.4)))
            if !allGood {
                Text("위의 주황색 항목을 마치기 전에는 단축키가 동작하지 않아요. ‘나중에 마저 하기’를 누르면 다음 실행 때 이 안내가 다시 열려요. 메뉴바 → 처음 안내…에서도 열 수 있어요.")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func row(_ mark: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(mark).frame(width: 22, alignment: .leading)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func status(_ ok: Bool, ok okText: String, bad: String) -> some View {
        Label(ok ? okText : bad, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .foregroundStyle(ok ? .green : .orange)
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
