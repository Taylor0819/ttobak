import AppKit
import SwiftUI
import TabSpellCore

// MARK: - 설정

final class SettingsModel: ObservableObject {
    static let saved = Notification.Name("SettingsModel.saved")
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

    var hasKey: Bool { !(provider == .openai ? openaiKey : openrouterKey).trimmingCharacters(in: .whitespaces).isEmpty }

    func startRecording() {
        recording = true
        pendingClash = nil
        hotKeyNote = ""
        _ = onHotKeyChange?(nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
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
                    VStack(alignment: .leading, spacing: 6) {
                        HotKeyControl(model: model)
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
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
