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

    /// 화면 미리보기 전용: 키체인과 설정을 읽지 않습니다.
    init(preview provider: Provider, key: String) {
        self.provider = provider
        openaiKey = provider == .openai ? key : ""
        openrouterKey = provider == .openrouter ? key : ""
        openaiModel = ""
        openrouterModel = ""
        hotKey = .default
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
                _ = try await LLMClient(appTitle: Brand.asciiName).complete(mode: .correct, text: "확인", config: config)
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
        VStack(alignment: .leading, spacing: 0) {
            sectionHead("모델 연결")
            GroupBox2 {
                GroupRow(label: "연결") {
                    SegmentTabs(selection: $model.provider, items: [(.openai, "OpenAI API 키"), (.openrouter, "OpenRouter")])
                }
                if model.provider == .openai {
                    GroupRow(label: "API 키") { FieldBox { SecureField("", text: $model.openaiKey, prompt: Text("sk-...")) } }
                    GroupRow(label: "모델") { ModelPickerField(provider: .openai, modelID: $model.openaiModel) }
                } else {
                    GroupRow(label: "로그인") {
                        HStack(spacing: 8) {
                            Button(model.openrouterKey.isEmpty ? "OpenRouter로 로그인" : "다시 로그인") { model.signInOpenRouter() }
                                .buttonStyle(AccentButtonStyle())
                            if !model.openrouterKey.isEmpty {
                                Button("연결 해제") { model.openrouterKey = ""; model.save() }.buttonStyle(PlainButtonStyle2())
                            }
                        }
                    }
                    GroupRow(label: "API 키") { FieldBox { SecureField("", text: $model.openrouterKey, prompt: Text("sk-or-...")) } }
                    GroupRow(label: "모델") { ModelPickerField(provider: .openrouter, modelID: $model.openrouterModel) }
                }
                GroupRow(divider: false) {
                    HStack(spacing: 10) {
                        Spacer().frame(width: 72)
                        Button("키 확인") { model.checkKey() }.buttonStyle(PlainButtonStyle2())
                            .disabled(!model.hasKey || model.check == .checking)
                        CheckStatus(check: model.check)
                        Spacer()
                        Link("키 만들기", destination: URL(string: model.provider == .openai
                            ? "https://platform.openai.com/api-keys" : "https://openrouter.ai/settings/keys")!)
                            .font(.system(size: 12)).foregroundStyle(Theme.accentC)
                    }
                }
            }
            DataNoticeBox(provider: model.provider).padding(.top, 8)

            sectionHead("단축키")
            GroupBox2 {
                GroupRow(label: "교정", divider: false) {
                    HStack(spacing: 8) {
                        HotKeyField(model: model)
                        Text("누르면 교정본, 한 번 더 누르면 AI 정제본").font(Theme.capFontC).foregroundStyle(Theme.ink2C)
                    }
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lock").font(.system(size: 12)).foregroundStyle(Theme.ink2C)
                Text("키는 이 맥의 키체인에만 저장돼요. 단축키를 누를 때만 그 입력창의 글이 \(model.provider.displayName)로 바로 가요. \(Brand.name) 서버는 없어요.")
                    .font(Theme.capFontC).foregroundStyle(Theme.ink2C).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 12).padding(.horizontal, 4)

            Spacer(minLength: 0)
            HStack {
                Text(model.status).font(Theme.capFontC).foregroundStyle(Theme.ink2C)
                Spacer()
                Button("저장") { model.save() }.buttonStyle(AccentButtonStyle()).keyboardShortcut(.defaultAction)
            }
            .padding(.vertical, 14)
        }
        .padding(.horizontal, 20).padding(.top, 4)
        .frame(width: Theme.settingsSize.width, height: Theme.settingsSize.height)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    private func sectionHead(_ t: String) -> some View {
        Text(t).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.ink2C)
            .padding(.top, 12).padding(.bottom, 6).padding(.horizontal, 4)
    }
}

/// 키 확인 결과 한 줄.
struct CheckStatus: View {
    let check: SettingsModel.KeyCheck
    var body: some View {
        switch check {
        case .unchecked: Text("짧은 글 하나로 실제 요청을 보내 봐요.").font(Theme.capFontC).foregroundStyle(Theme.ink2C)
        case .checking: ProgressView().controlSize(.small)
        case .ok: StatusLine(kind: .ok, text: "연결됐어요")
        case .failed(let m): StatusLine(kind: .bad, text: m)
        }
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
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 0) {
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

                HStack(spacing: 8) {
                    Spacer()
                    if step > 0 { Button("이전") { model.onboardingStep -= 1 }.buttonStyle(PlainButtonStyle2()) }
                    if step < titles.count - 1 {
                        Button("다음") { model.onboardingStep += 1 }.buttonStyle(AccentButtonStyle()).keyboardShortcut(.defaultAction)
                    } else {
                        Button(allGood ? "시작하기" : "나중에 마저 하기") { finish(allGood) }
                            .buttonStyle(AccentButtonStyle()).keyboardShortcut(.defaultAction)
                    }
                }
                .padding(.vertical, 18)
            }
            .padding(.horizontal, 26).padding(.top, 22)
        }
        .frame(width: Theme.onboardingSize.width, height: Theme.onboardingSize.height)
        .background(Color.white)
        .environment(\.colorScheme, .light)
        .onReceive(timer) { _ in trusted = AXIsProcessTrusted() }
    }

    private var allGood: Bool { trusted && model.check == .ok }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(0..<titles.count, id: \.self) { i in
                let on = i == step, done = i < step
                HStack(spacing: 9) {
                    ZStack {
                        Circle().fill(on ? Theme.accentC : .clear)
                        Circle().stroke(on || done ? Theme.accentC : Color(white: 0.78), lineWidth: 1.5)
                        if done {
                            Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Theme.accentC)
                        } else {
                            Text("\(i + 1)").font(.system(size: 11, weight: .semibold)).foregroundStyle(on ? .white : Theme.ink2C)
                        }
                    }
                    .frame(width: 20, height: 20)
                    Text(titles[i]).font(.system(size: 13, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.inkC : Theme.ink2C)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 7).fill(on ? Color.white : .clear)
                    .shadow(color: .black.opacity(on ? 0.08 : 0), radius: 0.5))
                .contentShape(Rectangle())
                .onTapGesture { model.onboardingStep = i }
            }
            Spacer()
        }
        .padding(.horizontal, 10).padding(.vertical, 16)
        .frame(width: Theme.sidebarWidth)
        .frame(maxHeight: .infinity)
        .background(Theme.sideBackground)
        .overlay(alignment: .trailing) { Rectangle().fill(Color(white: 0.925)).frame(width: 1) }
    }

    private func title(_ t: String) -> some View {
        Text(t).font(Theme.titleFontC).foregroundStyle(Theme.inkC).fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 6)
    }
    private func sub(_ t: String) -> some View {
        Text(t).font(Theme.subFontC).foregroundStyle(Theme.ink2C).lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true).padding(.bottom, 16)
    }
    private func cap(_ t: String) -> some View {
        Text(t).font(Theme.capFontC).foregroundStyle(Theme.ink2C).fixedSize(horizontal: false, vertical: true)
    }

    // 1. 사용 방법
    private var usage: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("어느 앱에서든, 단축키 한 번으로 맞춤법을 고쳐요.")
            sub("\(Brand.name)은 지금 입력창의 글(선택한 부분이 있으면 그 부분만)을 읽어서 바로 아래에 고친 글을 보여 줘요.")
            HStack(alignment: .top, spacing: 10) {
                card(keys: [KeyCap(text: model.hotKey.display)], extra: nil, title: "교정본", text: "맞춤법·띄어쓰기를 고친 글이 떠요.")
                card(keys: [KeyCap(text: model.hotKey.display)], extra: "한 번 더", title: "AI 정제본", text: "더 매끄럽게 다듬은 글. 또 누르면 교정본.")
                card(keys: [KeyCap(text: "Tab", primary: true), KeyCap(text: "Esc")], extra: nil, title: "넣기 · 닫기", text: "보이는 글을 입력창에 넣거나 닫아요.")
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 16)
            GroupBox2 {
                GroupRow(label: "단축키", divider: false) {
                    HStack(spacing: 8) { HotKeyField(model: model); cap("눌러서 바꿀 수 있어요") }
                }
            }
            if !model.status.isEmpty { cap(model.status).padding(.top, 8) }
        }
    }

    private func card(keys: [KeyCap], extra: String?, title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                ForEach(keys.indices, id: \.self) { keys[$0] }
                if let extra { Text(extra).font(.system(size: 11)).foregroundStyle(Theme.ink2C) }
            }
            .padding(.bottom, 8)
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.inkC).padding(.bottom, 2)
            Text(text).font(Theme.capFontC).foregroundStyle(Theme.ink2C).fixedSize(horizontal: false, vertical: true)
        }
        .padding(11)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.cardLine))
    }

    // 2. 권한
    private var permission: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("‘손쉬운 사용’ 권한을 켜 주세요")
            sub("다른 앱의 입력창을 읽고 고친 글을 넣으려면 이 권한이 필요해요. 단축키를 누를 때만 읽고, 비밀번호 칸이나 보안 입력 중에는 읽지 않아요.")
            cap("시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용").padding(.bottom, 6)
            GroupBox2 {
                GroupRow(divider: false) {
                    HStack(spacing: 10) {
                        AppIconView(size: 22)
                        Text(Brand.name).font(.system(size: 13)).foregroundStyle(Theme.inkC)
                        Spacer()
                        Capsule().fill(trusted ? Theme.accentC : Color(white: 0.85)).frame(width: 32, height: 18)
                            .overlay(alignment: trusted ? .trailing : .leading) {
                                Circle().fill(.white).frame(width: 14, height: 14).padding(2).shadow(radius: 0.5)
                            }
                    }
                }
            }
            .padding(.bottom, 14)
            HStack(spacing: 12) {
                if !trusted { Button("권한 설정 열기") { Permission.request() }.buttonStyle(AccentButtonStyle()) }
                StatusLine(kind: trusted ? .ok : .pending, text: trusted ? "권한이 켜져 있어요" : "아직 꺼져 있어요")
            }
            if !trusted {
                cap("켜면 여기가 바로 ‘권한이 켜져 있어요’로 바뀌고, 다음으로 넘어갈 수 있어요.").padding(.top, 10)
            }
        }
    }

    // 3. 모델 연결
    private var connect: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("모델 연결")
            sub("글을 고치고 다듬을 AI를 고르세요. 키는 이 맥의 키체인에만 저장돼요.")
            SegmentTabs(selection: $model.provider, items: [(.openai, "OpenAI API 키"), (.openrouter, "OpenRouter")])
                .padding(.bottom, 14)
                .onChange(of: model.provider) { _, _ in model.check = .unchecked }

            if model.provider == .openai {
                cap("API 키").padding(.bottom, 4)
                FieldBox { SecureField("", text: $model.openaiKey, prompt: Text("sk-...")) }
                    .onChange(of: model.openaiKey) { _, _ in model.check = .unchecked }
                    .padding(.bottom, 6)
                Link("키 만들기: platform.openai.com/api-keys", destination: URL(string: "https://platform.openai.com/api-keys")!)
                    .font(Theme.capFontC).foregroundStyle(Theme.accentC)
                cap("API는 ChatGPT 구독과 따로 결제돼요. 결제 수단이나 크레딧이 있어야 해요.").padding(.top, 4)
            } else {
                HStack(spacing: 10) {
                    Button(model.openrouterKey.isEmpty ? "OpenRouter로 로그인" : "다시 로그인") { model.signInOpenRouter() }
                        .buttonStyle(AccentButtonStyle())
                    cap("브라우저에서 로그인하면 키가 자동으로 들어와요.")
                }
                .padding(.bottom, 12)
                cap("또는 키 붙여 넣기").padding(.bottom, 4)
                FieldBox { SecureField("", text: $model.openrouterKey, prompt: Text("sk-or-...")) }
                    .onChange(of: model.openrouterKey) { _, _ in model.check = .unchecked }
                    .padding(.bottom, 6)
                Link("키 만들기: openrouter.ai/settings/keys", destination: URL(string: "https://openrouter.ai/settings/keys")!)
                    .font(Theme.capFontC).foregroundStyle(Theme.accentC)
            }
            GroupBox2 {
                GroupRow(label: "모델", divider: false) {
                    if model.provider == .openai {
                        ModelPickerField(provider: .openai, modelID: $model.openaiModel)
                    } else {
                        ModelPickerField(provider: .openrouter, modelID: $model.openrouterModel)
                    }
                }
            }
            .padding(.top, 12)
            .onChange(of: model.openaiModel) { _, _ in model.check = .unchecked }
            .onChange(of: model.openrouterModel) { _, _ in model.check = .unchecked }
            DataNoticeBox(provider: model.provider, showPolicy: false).padding(.top, 8)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Button("키 확인") { model.checkKey() }.buttonStyle(PlainButtonStyle2())
                    .disabled(!model.hasKey || model.check == .checking)
                CheckStatus(check: model.check)
            }
            .padding(.top, 12)
            if !model.status.isEmpty { cap(model.status).padding(.top, 6) }
        }
    }

    // 4. 보안
    private var security: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("키와 글은 이렇게 다뤄져요")
            HStack(alignment: .center, spacing: 0) {
                node("desktopcomputer", "이 맥", "키체인에 키 보관")
                ZStack(alignment: .top) {
                    Rectangle().fill(Theme.accentC).frame(height: 2).padding(.top, 20)
                    Text("누를 때, 그 글만").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accentC)
                }
                .overlay(alignment: .trailing) {
                    Image(systemName: "arrowtriangle.right.fill").font(.system(size: 8)).foregroundStyle(Theme.accentC).padding(.top, 21)
                }
                .padding(.bottom, 28)
                node("globe", model.provider.displayName, "고른 곳")
            }
            .padding(.top, 8)
            Text("중간에 거치는 \(Brand.name) 서버 — 없음")
                .font(Theme.capFontC).foregroundStyle(Theme.ink2C)
                .frame(maxWidth: .infinity).padding(.vertical, 5)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(white: 0.78), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .padding(.bottom, 14)
            VStack(alignment: .leading, spacing: 7) {
                secRow("key", "API 키는 이 맥의 키체인에만 저장돼요. 다른 곳에 보관하거나 보내지 않아요.")
                secRow("keyboard", "단축키를 누를 때만 그 입력창의 글을 읽어요. 평소 타이핑은 읽지도 보내지도 않아요.")
                secRow("arrow.right", "읽은 글은 이 맥에서 고른 곳(\(model.provider.displayName))으로 바로 가요. 그 밖의 서버는 거치지 않아요.")
                secRow("eye.slash", "\(Brand.name) 서버는 없어요. 앱을 만든 사람도 키와 글을 볼 수 없어요.")
                secRow("lock", "비밀번호 칸과 보안 입력 중에는 읽지 않아요.")
            }
            DataNoticeBox(provider: model.provider).padding(.top, 8)
        }
    }

    private func node(_ symbol: String, _ name: String, _ small: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 19, weight: .light)).foregroundStyle(Theme.inkC)
                .frame(width: 42, height: 42).background(RoundedRectangle(cornerRadius: 11).fill(Theme.iconTile))
            Text(name).font(.system(size: 12)).foregroundStyle(Theme.inkC)
            Text(small).font(.system(size: 11)).foregroundStyle(Theme.ink2C)
        }
        .frame(width: 96)
    }

    private func secRow(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(Theme.accentC).frame(width: 16)
            Text(text).font(.system(size: 12.5)).foregroundStyle(Theme.inkC).fixedSize(horizontal: false, vertical: true)
        }
    }

    // 5. 써 보기
    private var done: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("써 보기")
            HStack(spacing: 18) {
                StatusLine(kind: trusted ? .ok : .bad, text: trusted ? "손쉬운 사용 켜짐" : "손쉬운 사용이 꺼져 있어요 → 2단계")
                StatusLine(kind: model.check == .ok ? .ok : .bad,
                           text: model.check == .ok ? "모델 연결 확인됨"
                               : (model.check == .unchecked ? "모델 연결을 아직 확인하지 않았어요 → 3단계" : "모델 연결이 안 돼요 → 3단계"))
            }
            .padding(.bottom, 12)
            HStack(spacing: 4) {
                Text("아래 칸을 클릭하고").font(.system(size: 13))
                KeyCap(text: model.hotKey.display)
                Text("를 눌러 보세요.").font(.system(size: 13))
            }
            .foregroundStyle(Theme.inkC).padding(.bottom, 8)
            TextEditor(text: $tryText)
                .font(.system(size: 14))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 6).padding(.vertical, 5)
                .frame(height: 90)
                .background(RoundedRectangle(cornerRadius: Theme.controlCornerRadius).fill(.white))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlCornerRadius).stroke(Theme.accentC, lineWidth: 1))
                .shadow(color: Theme.accentTintC, radius: 2.5)
            if !allGood {
                cap("위의 ! 항목을 마치기 전에는 단축키가 동작하지 않아요. ‘나중에 마저 하기’를 누르면 다음 실행 때 이 안내가 다시 열려요. 메뉴바 → 처음 안내…에서도 열 수 있어요.")
                    .padding(.top, 10)
            }
        }
    }
}

/// 앱 아이콘 자리. 아이콘이 정해지면 Resources/AppIcon.icns(번들)로 들어오고 여기도 그걸 씁니다.
struct AppIconView: View {
    let size: CGFloat
    var body: some View {
        if let img = NSImage(named: "AppIcon") ?? Bundle.main.image(forResource: "AppIcon") {
            Image(nsImage: img).resizable().frame(width: size, height: size)
        } else {
            RoundedRectangle(cornerRadius: size * 0.23).fill(Theme.accentC).frame(width: size, height: size)
                .overlay(Text("또").font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(.white))
        }
    }
}

enum Permission {
    /// 시스템 안내 창을 띄워 목록에 앱을 올리고, 설정 화면을 엽니다. 켜는 것은 사용자가 합니다.
    static func request() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
