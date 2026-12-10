import AppKit
import ServiceManagement
import SwiftUI
import TtobakCore

// MARK: - 설정

final class SettingsModel: ObservableObject {
    static let saved = Notification.Name("SettingsModel.saved")
    /// 패널의 ‘기본으로’가 기본 말투를 바꿨을 때.
    static let toneChanged = Notification.Name("SettingsModel.toneChanged")
    /// AI 정제의 기본 말투와 ‘내 말투’ 한 줄. 고르는 즉시 저장합니다.
    @Published private(set) var tone: Tone = .basic
    @Published private(set) var customTone = ""
    /// 설정 창의 탭: 0 = 기본, 1 = 말투.
    @Published var settingsTab = 0
    private var isPreview = false
    private var toneWatch: NSObjectProtocol?
    @Published var provider: Provider {
        didSet { if provider != .openrouter { lastDirect = provider } }
    }
    /// OpenRouter를 보다가 ‘API 키’로 돌아올 때 고를 회사.
    private(set) var lastDirect: Provider = .openai
    @Published var keys: [Provider: String]
    @Published var models: [Provider: String]
    @Published var hotKey: HotKeySpec
    @Published var recording = false
    @Published var status = ""
    @Published var check: KeyCheck = .unchecked
    @Published var onboardingStep = 0

    enum KeyCheck: Hashable {
        case unchecked, checking, ok, failed(String)
    }

    private var monitor: Any?
    private let login = OpenRouterLogin()
    /// nil = 녹화 중이라 잠시 해제. 돌려주는 값 = macOS가 등록을 받아 줬는지.
    var onHotKeyChange: ((HotKeySpec?) -> Bool)?
    /// 시스템 단축키와 겹치는 조합을 눌렀을 때: 쓸지 다시 고를지 묻습니다.
    @Published var pendingClash: (spec: HotKeySpec, name: String)?
    @Published var hotKeyNote = ""
    /// 녹화 중 지금 누르고 있는 보조키 (⌃⌥⇧⌘), 키캡으로 보여 줍니다.
    @Published var recordingParts: [String] = []

    init() {
        let s = AppSettings.shared
        provider = s.provider
        keys = Dictionary(uniqueKeysWithValues: Provider.allCases.map { ($0, s.key(for: $0)) })
        models = Dictionary(uniqueKeysWithValues: Provider.allCases.map { ($0, s.model(for: $0)) })
        hotKey = s.hotKey
        tone = s.tone
        customTone = s.customTone
        if provider != .openrouter { lastDirect = provider }
        toneWatch = NotificationCenter.default.addObserver(forName: Self.toneChanged, object: nil, queue: .main) { [weak self] _ in
            self?.tone = AppSettings.shared.tone
        }
    }

    func pickTone(_ t: Tone) {
        tone = t
        if !isPreview { AppSettings.shared.tone = t }
    }

    func writeCustomTone(_ line: String) {
        customTone = line
        if Style.line(line).isEmpty && tone == .mine { pickTone(.basic) }
        if !isPreview { AppSettings.shared.customTone = line }
    }

    /// 화면 미리보기 전용.
    func previewTone(_ t: Tone, custom: String = "") {
        tone = t
        customTone = custom
    }

    /// 화면 미리보기 전용: 키체인과 설정을 읽지 않습니다.
    init(preview provider: Provider, key: String) {
        self.provider = provider
        keys = [provider: key]
        models = [:]
        hotKey = .default
        isPreview = true
        if provider != .openrouter { lastDirect = provider }
    }

    func save() {
        let s = AppSettings.shared
        s.provider = provider
        for p in Provider.allCases {
            s.setKey(keys[p] ?? "", for: p)
            s.setModel(models[p] ?? "", for: p)
        }
        status = "저장했어요."
        NotificationCenter.default.post(name: Self.saved, object: nil)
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

    var hasKey: Bool { !(keys[provider] ?? "").trimmingCharacters(in: .whitespaces).isEmpty }

    func keyBinding(_ p: Provider) -> Binding<String> {
        Binding(get: { self.keys[p] ?? "" }, set: { self.keys[p] = $0 })
    }
    func modelBinding(_ p: Provider) -> Binding<String> {
        Binding(get: { self.models[p] ?? "" }, set: { self.models[p] = $0 })
    }

    func startRecording() {
        recording = true
        pendingClash = nil
        hotKeyNote = ""
        recordingParts = []
        _ = onHotKeyChange?(nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] e in
            guard let self else { return e }
            if e.type == .flagsChanged {
                let f = e.modifierFlags
                self.recordingParts = [(f.contains(.control), "⌃"), (f.contains(.option), "⌥"), (f.contains(.shift), "⇧"), (f.contains(.command), "⌘")]
                    .filter(\.0).map(\.1)
                return e
            }
            if e.keyCode == 53 { self.stopRecording(nil); return nil }            // Esc = 취소
            var mods: UInt32 = 0
            if e.modifierFlags.contains(.command) { mods |= HotKeySpec.cmd }
            if e.modifierFlags.contains(.option) { mods |= HotKeySpec.option }
            if e.modifierFlags.contains(.control) { mods |= HotKeySpec.control }
            if e.modifierFlags.contains(.shift) { mods |= HotKeySpec.shift }
            let spec = HotKeySpec(keyCode: UInt32(e.keyCode), modifiers: mods)
            if !spec.isUsable {
                self.hotKeyNote = "⌘·⌥·⌃ 중 하나 이상과 함께 눌러 주세요."
            } else if let name = spec.clash {
                self.pendingClash = (spec, name)
                self.stopRecording(nil)
            } else {
                self.stopRecording(spec)
            }
            return nil
        }
    }

    func stopRecording(_ spec: HotKeySpec?) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        recordingParts = []
        if let spec {
            let previous = hotKey
            if onHotKeyChange?(spec) ?? true {
                hotKey = spec
                AppSettings.shared.hotKey = spec
                hotKeyNote = "단축키를 \(spec.display)(으)로 바꿨어요."
            } else {
                _ = onHotKeyChange?(previous)
                hotKeyNote = "macOS가 \(spec.display)를 받지 않았어요. 다른 조합을 골라 주세요."
            }
        } else {
            _ = onHotKeyChange?(hotKey)
        }
    }

    func acceptClash() {
        guard let p = pendingClash else { return }
        pendingClash = nil
        stopRecording(p.spec)
    }

    func signInOpenRouter() {
        status = "브라우저에서 OpenRouter 로그인을 마쳐 주세요…"
        login.start { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let key):
                self.keys[.openrouter] = key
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

/// 설정 창 (유리 · 600×842): 위쪽 쪽빛 띠, 그 위에 걸친 유리 카드. 탭 두 개 —
/// 기본(단축키, 모델 연결, 새 버전 확인)과 말투(AI 정제의 기본 말투, 내 말투). 아래 [저장].
struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    var openGuide: () -> Void = {}
    var trustedOverride: Bool? = nil                 // 미리보기 그림용
    var updates: Updates = .shared
    var prompts: TonePrompts = .shared
    @State private var trustedLive = AXIsProcessTrusted()
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    private var trusted: Bool { trustedOverride ?? trustedLive }
    private var ready: Bool { trusted && model.hasKey }

    var body: some View {
        ZStack(alignment: .top) {
            SettingsBand()
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.horizontal, 26).padding(.top, 46).frame(height: 118, alignment: .top)
                VStack(spacing: 18) {
                    if model.settingsTab == 0 {
                        hotKeyCard
                        connectCard
                        UpdateCard(updates: updates)
                    } else {
                        ToneSettings(model: model, prompts: prompts)
                    }
                }
                .padding(.horizontal, 20)
                Spacer(minLength: 0)
                footer.padding(.leading, 26).padding(.trailing, 20).padding(.bottom, 20)
            }
        }
        .frame(width: Theme.settingsSize.width, height: Theme.settingsSize.height)
        .ignoresSafeArea()
        .environment(\.colorScheme, .light)
        .tint(Theme.accentC)
        .onReceive(timer) { _ in trustedLive = AXIsProcessTrusted() }
    }

    // MARK: 머리

    private var header: some View {
        HStack(spacing: 12) {
            AppIconView(size: 36).shadow(color: Surface.deep.opacity(0.3), radius: 8, y: 6)
            Text("설정").textRole(.settingsTitle).tracking(-0.2)
            tabPicker.padding(.leading, 10)
            Spacer()
            HStack(spacing: 7) {
                Circle().fill(ready ? Color.white : Color.white.opacity(0.4)).frame(width: 8, height: 8)
                    .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 3).padding(-1.5))
                Text(ready ? "준비됐어요" : "준비 안 됨").font(.system(size: 13))
                Text("· \(model.provider.displayName)").font(.system(size: 13)).opacity(0.72)
            }
            .foregroundStyle(.white)
            .padding(.leading, 11).padding(.trailing, 14).frame(height: 34)
            .glass(.pill, radius: 17)
            .help(ready ? "단축키를 쓸 수 있어요" : (trusted ? "키를 넣고 키 확인을 눌러 주세요" : "손쉬운 사용 권한이 꺼져 있어요"))
        }
    }

    private var tabPicker: some View {
        HStack(spacing: 2) {
            ForEach(Array(["기본", "말투"].enumerated()), id: \.offset) { i, name in
                let on = model.settingsTab == i
                Button { model.settingsTab = i } label: {
                    Text(name).font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(on ? Theme.accentC : .white)
                        .frame(width: 56, height: 28)
                        .background(Capsule().fill(on ? Color.white : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .glass(.pill, radius: 17)
    }

    // MARK: 단축키 카드

    private var hotKeyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "keyboard").font(.system(size: 13)).foregroundStyle(Theme.accentC)
                Text("교정 단축키").textRole(.cardTitle)
                Spacer()
                if model.recording {
                    Text("새 단축키를 누르세요… (Esc 취소)").font(.system(size: 12)).foregroundStyle(Theme.accentC)
                }
            }
            HStack(spacing: 16) {
                HStack(spacing: 6) {
                    if model.recording {
                        ForEach(Array(model.recordingParts.enumerated()), id: \.offset) { BigKeyCap(text: $0.element, size: 40, ringed: true) }
                        BigKeyCap(text: "?", size: 40, placeholder: true)
                    } else {
                        ForEach(Array(model.hotKey.parts.enumerated()), id: \.offset) { BigKeyCap(text: $0.element, size: 40) }
                    }
                }
                (Text("한 번 누르면 ") + Text("교정본").fontWeight(.semibold).foregroundColor(Theme.inkC) + Text(",\n한 번 더 누르면 ")
                 + Text("AI 정제본").fontWeight(.semibold).foregroundColor(Theme.inkC))
                    .font(.system(size: 13)).foregroundStyle(Theme.ink2C).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if model.recording {
                    Button("취소") { model.stopRecording(nil) }.buttonStyle(CapsuleSecondaryStyle())
                } else {
                    Button("단축키 바꾸기") { model.startRecording() }.buttonStyle(CapsuleSecondaryStyle())
                }
            }
            if let p = model.pendingClash {
                VStack(alignment: .leading, spacing: 8) {
                    NoticeBox(headline: "\(p.spec.display)는 macOS에서 ‘\(p.name)’에 쓰는 단축키예요.",
                              detail: "그래도 쓰면 그 기능 대신 \(Brand.name)가 열려요.")
                    HStack(spacing: 8) {
                        Button("다시 고르기") { model.startRecording() }.buttonStyle(CapsulePrimaryStyle())
                        Button("그래도 쓰기") { model.acceptClash() }.buttonStyle(CapsuleSecondaryStyle())
                    }
                }
            } else if !model.hotKeyNote.isEmpty {
                Text(model.hotKeyNote).font(.system(size: 12)).foregroundStyle(Theme.ink2C)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(.onLight, radius: 20)
    }

    // MARK: 모델 연결 카드

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "link").font(.system(size: 13)).foregroundStyle(Theme.accentC)
                Text("모델 연결").textRole(.cardTitle)
            }
            HStack(spacing: 6) {
                tile(openRouter: false, "AI", "API 키", "OpenAI·Anthropic·Google·Grok")
                tile(openRouter: true, "OR", "OpenRouter", "로그인 또는 키 · 무료 모델")
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accentC.opacity(0.07)))
            VStack(spacing: 0) {
                keySection.padding(.horizontal, 14).padding(.vertical, 12)
                Rectangle().fill(Surface.hairline).frame(height: 1)
                modelSection.padding(.horizontal, 14).padding(.vertical, 12)
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Surface.hairline, lineWidth: 1))
            NoticeBox(headline: DataNotice.sendLine(model.provider), detail: DataNotice.policyLine(model.provider))
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(.onLight, radius: 20)
    }

    private func tile(openRouter: Bool, _ logo: String, _ t1: String, _ t2: String) -> some View {
        let on = (model.provider == .openrouter) == openRouter
        return Button {
            model.provider = openRouter ? .openrouter : model.lastDirect
            model.check = .unchecked
        } label: {
            HStack(spacing: 10) {
                Text(logo).font(.system(size: 12, weight: .bold))
                    .foregroundStyle(on ? .white : Theme.ink2C)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8).fill(on ? Theme.accentC : Color.white.opacity(0.6)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(t1).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(on ? Theme.accentC : Color(white: 0.23))
                    Text(t2).font(.system(size: 12)).foregroundStyle(Theme.ink2C)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.accentC, lineWidth: 1.5))
                        .shadow(color: Surface.deep2.opacity(0.10), radius: 6, y: 4)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var keySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.provider != .openrouter {
                CompanyPicker(model: model).padding(.bottom, 10)
                HStack {
                    Text("\(model.provider.displayName) API 키").font(.system(size: 12)).foregroundStyle(Theme.ink2C)
                    Spacer()
                    makeKeyLink(model.provider.keyPage)
                }
                .padding(.bottom, 6)
                keyRow(text: model.keyBinding(model.provider), prompt: model.provider.keyPrompt)
                    .id(model.provider)
            } else {
                let signedOut = (model.keys[.openrouter] ?? "").isEmpty
                HStack(spacing: 12) {
                    Button(signedOut ? "OpenRouter로 로그인" : "다시 로그인") { model.signInOpenRouter() }
                        .buttonStyle(signedOut ? AnyButtonStyle(CapsulePrimaryStyle()) : AnyButtonStyle(CapsuleSecondaryStyle()))
                    Text("브라우저에서 로그인하면 키가 자동으로 들어와요.").font(.system(size: 12.5)).foregroundStyle(Theme.ink2C)
                    Spacer(minLength: 0)
                    if !signedOut {
                        Button("연결 해제") { model.keys[.openrouter] = ""; model.check = .unchecked; model.save() }
                            .buttonStyle(TextButtonStyle())
                    }
                }
                HStack(spacing: 10) {
                    Rectangle().fill(Surface.hairline).frame(height: 1)
                    Text("또는 키 붙여넣기").font(.system(size: 12)).foregroundStyle(Theme.ink3C).fixedSize()
                    Rectangle().fill(Surface.hairline).frame(height: 1)
                    makeKeyLink(Provider.openrouter.keyPage)
                }
                .padding(.vertical, 9)
                keyRow(text: model.keyBinding(.openrouter), prompt: Provider.openrouter.keyPrompt)
            }
            CheckStatus(check: model.check).padding(.top, 8)
            HStack(spacing: 6) {
                Image(systemName: "lock").font(.system(size: 11))
                Text("키는 이 맥의 키체인에만 저장돼요. \(Brand.name) 서버는 없어요.")
            }
            .font(.system(size: 12)).foregroundStyle(Theme.ink2C).padding(.top, 6)
        }
    }

    private func makeKeyLink(_ url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack(spacing: 3) { Text("키 만들기"); Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold)) }
        }
        .font(.system(size: 12)).foregroundStyle(Theme.accentC).fixedSize()
    }

    private func keyRow(text: Binding<String>, prompt: String) -> some View {
        HStack(spacing: 8) {
            SecureField("", text: text, prompt: Text(prompt).foregroundStyle(Theme.ink3C))
                .textFieldStyle(.plain).font(.system(size: 13, design: .monospaced)).foregroundStyle(Theme.inkC)
                .padding(.horizontal, 11).frame(height: 34)
                .whitePlate(radius: 11, stroke: true)
                .onChange(of: text.wrappedValue) { _, _ in model.check = .unchecked }
            Button("키 확인") { model.checkKey() }
                .buttonStyle(CapsulePrimaryStyle(height: 34))
                .disabled(!model.hasKey || model.check == .checking)
        }
    }

    private var modelSection: some View {
        ModelPickerField(provider: model.provider, modelID: model.modelBinding(model.provider),
                         apiKey: model.keys[model.provider] ?? "")
            .id(model.provider)
            .onChange(of: model.models) { _, _ in model.check = .unchecked }
    }

    // MARK: 아래

    private var footer: some View {
        HStack(spacing: 18) {
            Button { openGuide() } label: {
                HStack(spacing: 6) { Image(systemName: "arrow.counterclockwise"); Text("처음 안내 다시 보기") }
            }
            .buttonStyle(TextButtonStyle())
            LoginItemToggle()
            if !model.status.isEmpty {
                Text(model.status).font(.system(size: 12)).foregroundStyle(Theme.ink2C).lineLimit(1).padding(.leading, 12)
            }
            Spacer()
            Button { model.save() } label: {
                HStack(spacing: 10) { Text("저장"); Image(systemName: "arrow.right").font(.system(size: 15, weight: .semibold)) }
            }
            .buttonStyle(PillButtonStyle(height: 42)).keyboardShortcut(.defaultAction)
        }
    }
}

// MARK: - 말투

/// 말투마다의 예시. 정해 둔 글이라 요청을 보내지 않습니다. 기본이 아닌 말투의 예시는 말투 묶음(TonePack)에 있습니다.
enum ToneExample {
    private static let sample = "내일 회의 3시로 바꿀수 있어? 자료가 아직 다 안됐어 미안"
    static func before(_ tone: Tone, _ pack: TonePack) -> String { pack.onboarding(tone)?.before ?? sample }
    static func after(_ tone: Tone, _ pack: TonePack) -> String? {
        tone == .basic ? "내일 회의 3시로 바꿀 수 있어? 자료가 아직 다 안 됐어, 미안." : pack.onboarding(tone)?.after
    }
}

/// 말투 고르기 목록. onDeep = 처음 안내의 짙은 바탕 위.
struct ToneList: View {
    @ObservedObject var model: SettingsModel
    var onDeep = false

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Tone.available(custom: model.customTone), id: \.self) { t in
                let on = model.tone == t
                Button { model.pickTone(t) } label: {
                    HStack(spacing: 10) {
                        Text(t.label).font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(on ? Theme.accentC : (onDeep ? .white : Theme.inkC))
                            .frame(width: 62, alignment: .leading)
                        Text(t.summary).font(.system(size: 11.5))
                            .foregroundStyle(on ? Theme.ink2C : (onDeep ? Color.white.opacity(0.75) : Theme.ink2C))
                            .lineLimit(1).minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                        if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.accentC) }
                    }
                    .padding(.horizontal, 12).frame(height: onDeep ? 38 : 31)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(on ? Color.white : (onDeep ? Color.white.opacity(0.10) : Color.white.opacity(0.45))))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(on && !onDeep ? Theme.accentC : .clear, lineWidth: 1.5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// 고른 말투의 전·후.
struct ToneBeforeAfter: View {
    let tone: Tone
    let custom: String
    var pack: TonePack = .builtIn

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            box("쓴 글", ToneExample.before(tone, pack), strong: false)
            box("\(tone.label)", ToneExample.after(tone, pack) ?? "‘\(Style.line(custom))’ 말투로 다듬어요.", strong: true)
        }
    }

    private func box(_ title: String, _ text: String, strong: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(strong ? Theme.accentC : Theme.ink2C)
            Text(text).font(.system(size: 14)).foregroundStyle(strong ? Theme.inkC : Theme.ink2C)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .whitePlate(radius: 14, stroke: true)
    }
}

/// ‘내 말투’ 한 줄 입력.
struct CustomToneField: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        HStack(spacing: 8) {
            Text("이런 말투로:").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.accentC)
            TextField("", text: Binding(get: { model.customTone }, set: { model.writeCustomTone($0) }),
                      prompt: Text("예: 담백하게, 끝은 ~요로").foregroundStyle(Theme.ink3C))
                .textFieldStyle(.plain).font(.system(size: 13)).foregroundStyle(Theme.inkC)
        }
        .padding(.horizontal, 12).frame(height: 36)
        .whitePlate(radius: 11, stroke: true)
    }
}

/// 설정 창의 말투 탭.
struct ToneSettings: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var prompts: TonePrompts

    var body: some View {
        VStack(spacing: 10) {
            card("sparkles", "AI 정제의 기본 말투") {
                Text("패널에서 말투를 바꾸면(← →) 그 글을 다시 보내요. 바꿀 때마다 요청이 한 번 더 나가요.")
                    .font(.system(size: 12)).foregroundStyle(Theme.ink2C).fixedSize(horizontal: false, vertical: true)
                ToneList(model: model)
                ToneBeforeAfter(tone: model.tone, custom: model.customTone, pack: prompts.current.pack)
            }
            card("pencil", "내 말투") {
                CustomToneField(model: model)
            }
            promptCard
        }
        .onAppear { prompts.reload() }
    }

    /// 말투 지시문을 어디서 가져와 쓰는지.
    private var promptCard: some View {
        let local = prompts.current.origin == .local || prompts.current.localProblem != nil
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("말투 지시문 자동 업데이트").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.inkC)
                Text(prompts.status).font(.system(size: 11.5))
                    .foregroundStyle(local ? Theme.accentC : Theme.ink2C).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Toggle("말투 지시문 자동 업데이트", isOn: Binding(get: { prompts.autoUpdate }, set: { prompts.setAutoUpdate($0) }))
                .labelsHidden().toggleStyle(.switch).controlSize(.mini)
        }
        .help("앱을 켤 때와 하루 한 번 프로젝트의 GitHub에서 말투 지시문을 받아요. 글과 키는 보내지 않아요. 끄면 앱에 들어 있는 것을 써요.")
        .padding(.horizontal, 18).frame(height: 54)
        .glass(.onLight, radius: 20)
    }

    private func card<C: View>(_ symbol: String, _ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(Theme.accentC)
                Text(title).textRole(.cardTitle)
            }
            content()
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(.onLight, radius: 20)
    }
}

/// ‘API 키’ 안에서 어느 회사 키인지.
struct CompanyPicker: View {
    @ObservedObject var model: SettingsModel
    var onDeep = false
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Provider.direct, id: \.self) { p in
                let on = model.provider == p
                Button { model.provider = p; model.check = .unchecked } label: {
                    Text(p.displayName).font(.system(size: 12.5, weight: on ? .semibold : .medium))
                        .foregroundStyle(on ? (onDeep ? Theme.accentC : .white) : (onDeep ? .white : Theme.ink2C))
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .background(Capsule().fill(on ? (onDeep ? Color.white : Theme.accentC)
                                                      : (onDeep ? Color.white.opacity(0.14) : Theme.accentC.opacity(0.07))))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// 로그인 시 열기 (기본 꺼짐). macOS의 로그인 항목(SMAppService)에 또박을 올리거나 내립니다.
struct LoginItemToggle: View {
    @State private var on = SMAppService.mainApp.status == .enabled
    @State private var note = ""
    var body: some View {
        Toggle(isOn: Binding(get: { on }, set: set)) {
            Text("로그인 시 열기").font(.system(size: 13)).foregroundStyle(Theme.ink2C)
        }
        .toggleStyle(.switch).controlSize(.mini)
        .help(note.isEmpty ? "맥에 로그인하면 \(Brand.name)가 메뉴바에 저절로 켜져요." : note)
    }
    private func set(_ v: Bool) {
        do {
            if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            note = ""
        } catch {
            note = "바꾸지 못했어요: \(error.localizedDescription)"
        }
        on = SMAppService.mainApp.status == .enabled
        // 시스템 설정에서 승인이 필요하면(requiresApproval) 로그인 항목 설정을 엽니다.
        if v, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}

/// 버튼 모양을 조건에 따라 고를 때.
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: ButtonStyle>(_ s: S) { make = { AnyView(s.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

/// 키 확인 결과 한 줄. onDeep = 짙은 유리 위(처음 안내)에서 흰 글자.
struct CheckStatus: View {
    let check: SettingsModel.KeyCheck
    var onDeep = false
    var body: some View {
        switch check {
        case .unchecked:
            if !onDeep { Text("짧은 글 하나로 실제 요청을 보내 봐요.").font(.system(size: 12)).foregroundStyle(Theme.ink2C) }
        case .checking:
            ProgressView().controlSize(.small).tint(onDeep ? .white : Theme.accentC)
        case .ok:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                Text("연결됐어요").fontWeight(.semibold)
            }
            .font(.system(size: 13)).foregroundStyle(onDeep ? Color.white : Theme.accentC)
        case .failed(let m):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.circle")
                Text(m).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 12.5)).foregroundStyle(onDeep ? Color.white : Theme.inkC)
        }
    }
}


/// 앱 아이콘 (로고 1-C-4). 앱 번들 안에서는 번들 아이콘, 개발 실행·미리보기에서는 Resources/의 PNG를 씁니다.
struct AppIconView: View {
    let size: CGFloat
    static var image: NSImage? = {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns") { return NSImage(contentsOf: url) }
        let dev = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/AppIcon-1024.png")
        return NSImage(contentsOf: dev)
    }()
    var body: some View {
        if let img = Self.image {
            Image(nsImage: img).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            RoundedRectangle(cornerRadius: size * 0.23).fill(.white).frame(width: size, height: size)
                .overlay(RoundedRectangle(cornerRadius: size * 0.23).stroke(Theme.groupLine))
                .overlay(Wordmark(size: size * 0.3))
        }
    }
}

/// 글자 로고: "또박" + 쪽빛 캐럿 (스펙 §8: 시스템 글꼴 semibold, 2pt 캡슐).
struct Wordmark: View {
    var size: CGFloat = 17
    var body: some View {
        HStack(spacing: size * 0.12) {
            Text(Brand.name).font(.system(size: size, weight: .bold)).foregroundStyle(Theme.inkC)
            Capsule().fill(Theme.accentC).frame(width: max(2, size * 0.11), height: size * 1.25)
        }
    }
}

enum Permission {
    /// 시스템 안내 창을 띄워 목록에 앱을 올리고, 설정 화면을 엽니다. 켜는 것은 사용자가 합니다.
    static func request() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        openSettings()
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private static let trustedBuildKey = "lastTrustedBuild"

    private static var currentBuild: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"
    }

    /// 업데이트 뒤라서 목록의 또박이 예전 버전의 것인 상황.
    static var isStale: Bool {
        UpdateCheck.permissionIsStale(trusted: AXIsProcessTrusted(),
                                      lastTrustedBuild: UserDefaults.standard.string(forKey: trustedBuildKey),
                                      currentBuild: currentBuild, onboarded: AppSettings.shared.onboarded)
    }

    /// 권한이 있는 빌드를 적어 둡니다. 1.2.2 이하에서 올라와 적힌 것이 없으면 "earlier"로 남겨,
    /// 안내를 중간에 닫았다 다시 켜도 업데이트 뒤라는 것을 알 수 있게 합니다.
    static func remember() {
        let d = UserDefaults.standard
        let stored = d.string(forKey: trustedBuildKey)
        if AXIsProcessTrusted() {
            if stored != currentBuild { d.set(currentBuild, forKey: trustedBuildKey) }
        } else if stored == nil, AppSettings.shared.onboarded {
            d.set("earlier", forKey: trustedBuildKey)
        }
    }

    /// 손쉬운 사용 목록에서 또박의 항목만 지웁니다 (`tccutil reset Accessibility <또박의 ID>`).
    /// 다른 앱은 그대로이고, 새 권한은 사용자가 직접 켭니다. 버튼을 눌렀을 때만 부릅니다.
    static func removeOldEntry(then done: @escaping (Bool) -> Void) {
        guard let id = Bundle.main.bundleIdentifier, !id.isEmpty else { done(false); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            p.arguments = ["reset", "Accessibility", id]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            var ok = false
            if (try? p.run()) != nil { p.waitUntilExit(); ok = p.terminationStatus == 0 }
            DispatchQueue.main.async { done(ok) }
        }
    }
}
