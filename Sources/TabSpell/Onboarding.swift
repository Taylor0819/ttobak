import AppKit
import SwiftUI
import TabSpellCore

// MARK: - 실제 패널을 SwiftUI 안에

/// 진짜 패널 카드(PanelCard)를 그대로 SwiftUI에 넣습니다. 처음 안내의 데모가 늘 제품과 같게 보이도록.
struct PanelCardView: NSViewRepresentable {
    let content: PanelContent
    let key: String          // 내용이 바뀔 때만 다시 그리기 위한 표시
    let hotKey: String

    final class Holder: NSView {
        let card = PanelCard()
        var key = ""
        override var intrinsicContentSize: NSSize { card.intrinsicContentSize }
        override var isFlipped: Bool { true }
        override func layout() {
            super.layout()
            card.frame = NSRect(x: 0, y: 0, width: Theme.panelWidth, height: card.fittingHeight)
        }
    }

    func makeNSView(context: Context) -> Holder {
        let h = Holder()
        h.addSubview(h.card)
        return h
    }

    func updateNSView(_ h: Holder, context: Context) {
        guard h.key != key else { return }
        h.key = key
        h.card.hotKeyText = hotKey
        h.card.render(content)
        h.invalidateIntrinsicContentSize()
        h.needsLayout = true
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Holder, context: Context) -> CGSize? {
        CGSize(width: Theme.panelWidth, height: nsView.card.fittingHeight)
    }
}

// MARK: - 1단계 데모

/// 데모 한 장면.
struct DemoFrame {
    var field: String
    var caret = true
    var hotKeyDown = false
    var tabDown = false
    var panel: PanelContent?
    var panelKey = ""
    var flash = false
    var caption: Int      // 0~3: 아래 단계 표시 중 어느 것이 지금인지
    var duration: Double
}

enum DemoScript {
    static let source = "안녕 하세요. 오늘 날씨가 좋내요. 내일 회의는 3시 에 할께요."
    static let fixed = "안녕하세요. 오늘 날씨가 좋네요. 내일 회의는 3시에 할게요."
    static let refined = "안녕하세요. 오늘은 날씨가 참 좋네요. 내일 회의는 3시에 하겠습니다."

    static func frames() -> [DemoFrame] {
        var f: [DemoFrame] = []
        let chars = Array(source)
        for i in 0...chars.count {
            f.append(DemoFrame(field: String(chars[0..<i]), caption: 0, duration: 0.055))
        }
        let c = PanelContent.result(mode: .correct, source: source, result: fixed, otherReady: false)
        let r = PanelContent.result(mode: .refine, source: source, result: refined, otherReady: true)
        f.append(DemoFrame(field: source, caption: 0, duration: 0.7))
        f.append(DemoFrame(field: source, hotKeyDown: true, caption: 1, duration: 0.3))
        f.append(DemoFrame(field: source, panel: .loading(.correct), panelKey: "l1", caption: 1, duration: 0.8))
        f.append(DemoFrame(field: source, panel: c, panelKey: "c", caption: 1, duration: 2.4))
        f.append(DemoFrame(field: source, hotKeyDown: true, panel: c, panelKey: "c", caption: 2, duration: 0.3))
        f.append(DemoFrame(field: source, panel: .loading(.refine), panelKey: "l2", caption: 2, duration: 0.8))
        f.append(DemoFrame(field: source, panel: r, panelKey: "r", caption: 2, duration: 2.4))
        f.append(DemoFrame(field: source, tabDown: true, panel: r, panelKey: "r", caption: 3, duration: 0.3))
        f.append(DemoFrame(field: refined, caret: false, flash: true, caption: 3, duration: 0.9))
        f.append(DemoFrame(field: refined, caret: false, caption: 3, duration: 1.8))
        return f
    }

    /// 움직임 줄이기: 되풀이하지 않고 가장 많이 알려 주는 한 장면(교정본이 뜬 모습)을 멈춰 보여 줍니다.
    static var still: DemoFrame {
        DemoFrame(field: source, caret: false,
                  panel: .result(mode: .correct, source: source, result: fixed, otherReady: false),
                  panelKey: "c", caption: 1, duration: 0)
    }
}

/// 글을 틀리게 씀 → 단축키 → 패널(교정본) → 한 번 더 → AI 정제본 → Tab → 입력창에 들어감. 계속 되풀이.
struct DemoView: View {
    let hotKey: HotKeySpec
    var fixedFrame: DemoFrame? = nil         // 미리보기 그림용
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frame = DemoScript.frames()[0]
    @State private var loop: Task<Void, Never>?

    private var shown: DemoFrame { fixedFrame ?? (reduceMotion ? DemoScript.still : frame) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14).fill(Theme.groupBackground)
                VStack(alignment: .leading, spacing: Theme.panelGapBelowField) {
                    mockField
                    if let p = shown.panel {
                        PanelCardView(content: p, key: shown.panelKey, hotKey: hotKey.display)
                            .frame(width: Theme.panelWidth)
                            .shadow(color: .black.opacity(0.14), radius: 16, y: 8)
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: -8)),
                                                    removal: .opacity.combined(with: .scale(scale: 0.97, anchor: .top))))
                    }
                    Spacer(minLength: 0)
                }
                .padding(22)
                keysOverlay.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            .frame(height: 270)
            steps
        }
        .onAppear(perform: start)
        .onDisappear { loop?.cancel(); loop = nil }
    }

    private var mockField: some View {
        HStack(spacing: 0) {
            Text(shown.field).font(.system(size: 15)).foregroundStyle(Theme.inkC)
            if shown.caret { Rectangle().fill(Theme.accentC).frame(width: 1.5, height: 18).padding(.leading, 1) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).frame(width: Theme.panelWidth, height: 40)
        .background(RoundedRectangle(cornerRadius: 8).fill(shown.flash ? Theme.accentTintC : .white))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.accentC, lineWidth: 1))
        .shadow(color: Theme.accentTintC, radius: 3)
    }

    private var keysOverlay: some View {
        HStack(spacing: 14) {
            HStack(spacing: 4) {
                ForEach(Array(hotKey.parts.enumerated()), id: \.offset) {
                    KeyCap(text: $0.element, large: true, pressed: shown.hotKeyDown)
                }
            }
            KeyCap(text: "Tab", large: true, pressed: shown.tabDown)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.9)))
    }

    private var steps: some View {
        let items: [(String, String)] = [
            ("글을 쓰다가", ""), (hotKey.display, "교정본"), ("한 번 더", "AI 정제본"), ("Tab", "입력창에 넣기"),
        ]
        return HStack(spacing: 8) {
            ForEach(items.indices, id: \.self) { i in
                let on = shown.caption == i
                HStack(spacing: 6) {
                    Text("\(i + 1)").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(on ? .white : Theme.ink2C)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(on ? Theme.accentC : Theme.segmentBackgroundC))
                    Text(items[i].1.isEmpty ? items[i].0 : "\(items[i].0) → \(items[i].1)")
                        .font(.system(size: 13, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.inkC : Theme.ink2C)
                }
                if i < items.count - 1 { Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(Theme.ink3C) }
            }
        }
    }

    private func start() {
        guard fixedFrame == nil, !reduceMotion, loop == nil else { return }
        let frames = DemoScript.frames()
        loop = Task { @MainActor in
            while !Task.isCancelled {
                for f in frames {
                    if Task.isCancelled { return }
                    withAnimation(.easeOut(duration: 0.22)) { frame = f }
                    try? await Task.sleep(nanoseconds: UInt64(f.duration * 1_000_000_000))
                }
            }
        }
    }
}

// MARK: - 처음 안내

struct OnboardingView: View {
    @ObservedObject var model: SettingsModel
    var finish: (_ complete: Bool) -> Void
    var demoFrame: DemoFrame? = nil                  // 미리보기 그림용
    var trustedOverride: Bool? = nil                 // 미리보기 그림용
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var trustedLive = AXIsProcessTrusted()
    @State private var tryText = "안녕 하세요. 오늘 날씨가 좋내요. 내일 회의는 3시 에 할께요."
    @State private var flowDrawn: CGFloat = 0
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private let titles = ["사용 방법", "손쉬운 사용 권한", "모델 연결", "보안", "써 보기"]

    private var step: Int { model.onboardingStep }
    private var trusted: Bool { trustedOverride ?? trustedLive }
    private var allGood: Bool { trusted && model.check == .ok }
    private var motion: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.28) }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    page.id(step)
                        .transition(reduceMotion ? .identity
                                    : .asymmetric(insertion: .opacity.combined(with: .offset(x: 24)), removal: .opacity))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                nav
            }
            .padding(.horizontal, 40).padding(.top, 36)
        }
        .frame(width: Theme.onboardingSize.width, height: Theme.onboardingSize.height)
        .background(Color.white)
        .environment(\.colorScheme, .light)
        .tint(Theme.accentC)
        .onReceive(timer) { _ in
            let t = AXIsProcessTrusted()
            if t != trustedLive {
                withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7)) { trustedLive = t }
            }
        }
    }

    private func go(_ i: Int) { withAnimation(motion) { model.onboardingStep = max(0, min(titles.count - 1, i)) } }

    @ViewBuilder private var page: some View {
        switch step {
        case 0: usage
        case 1: permission
        case 2: connect
        case 3: security
        default: tryIt
        }
    }

    private var nav: some View {
        HStack(spacing: 10) {
            Spacer()
            if step > 0 { Button("이전") { go(step - 1) }.buttonStyle(PlainButtonStyle2()) }
            if step < titles.count - 1 {
                Button("다음") { go(step + 1) }.buttonStyle(AccentButtonStyle()).keyboardShortcut(.defaultAction)
            } else {
                Button(allGood ? "시작하기" : "나중에 마저 하기") { finish(allGood) }
                    .buttonStyle(AccentButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(.vertical, 24)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                AppIconView(size: 30)
                Text(Brand.name).font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.inkC)
            }
            .padding(.horizontal, 10).padding(.bottom, 22)
            ForEach(0..<titles.count, id: \.self) { i in
                let on = i == step, done = i < step
                HStack(spacing: 10) {
                    ZStack {
                        Circle().fill(on ? Theme.accentC : .clear)
                        Circle().stroke(on || done ? Theme.accentC : Theme.pendingDot, lineWidth: 1.5)
                        if done {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(Theme.accentC)
                        } else {
                            Text("\(i + 1)").font(.system(size: 12, weight: .semibold)).foregroundStyle(on ? .white : Theme.ink2C)
                        }
                    }
                    .frame(width: 22, height: 22)
                    Text(titles[i]).font(.system(size: 14, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.inkC : Theme.ink2C)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(on ? Color.white : .clear)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.black.opacity(on ? 0.08 : 0), lineWidth: 0.5)))
                .contentShape(Rectangle())
                .onTapGesture { go(i) }
            }
            Spacer()
        }
        .padding(.horizontal, 14).padding(.vertical, 28)
        .frame(width: 230)
        .frame(maxHeight: .infinity)
        .background(Theme.sideBackground)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color(red: 0xEC / 255, green: 0xEC / 255, blue: 0xEE / 255)).frame(width: 1)
        }
    }

    private func title(_ t: String) -> some View {
        Text(t).font(.system(size: 26, weight: .semibold)).tracking(-0.3).foregroundStyle(Theme.inkC)
            .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
    }
    private func sub(_ t: String) -> some View {
        Text(t).font(.system(size: 15)).foregroundStyle(Theme.ink2C).lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true).padding(.bottom, 24)
    }
    private func cap(_ t: String) -> some View {
        Text(t).font(.system(size: 13)).foregroundStyle(Theme.ink2C).fixedSize(horizontal: false, vertical: true)
    }

    // 1. 사용 방법: 보여 주며 알려 주기
    private var usage: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("단축키 한 번이면 고쳐져요")
            sub("어느 앱에서든 글을 쓰다가 단축키를 누르면, 바로 아래에 고친 글이 떠요.")
            DemoView(hotKey: model.hotKey, fixedFrame: demoFrame)
                .padding(.bottom, 22)
            HStack(alignment: .top, spacing: 14) {
                Text("내 단축키").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.inkC).padding(.top, 5)
                HotKeyControl(model: model, large: true)
            }
        }
    }

    // 2. 권한
    private var permission: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("‘손쉬운 사용’ 권한을 켜 주세요")
            sub("다른 앱의 입력창을 읽고, 고친 글을 넣으려면 필요해요.\n단축키를 누를 때만 읽고, 비밀번호 칸은 읽지 않아요.")
            cap("시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용").padding(.bottom, 10)
            HStack(spacing: 14) {
                AppIconView(size: 34)
                Text(Brand.name).font(.system(size: 16)).foregroundStyle(Theme.inkC)
                Spacer()
                Capsule().fill(trusted ? Theme.accentC : Color(white: 0.85)).frame(width: 46, height: 26)
                    .overlay(alignment: trusted ? .trailing : .leading) {
                        Circle().fill(.white).frame(width: 22, height: 22).padding(2)
                            .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                    }
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.groupBackground))
            .padding(.bottom, 22)
            HStack(spacing: 14) {
                if !trusted {
                    Button("권한 설정 열기") { Permission.request() }.buttonStyle(AccentButtonStyle())
                    StatusLine(kind: .pending, text: "아직 꺼져 있어요")
                } else {
                    StatusLine(kind: .ok, text: "권한이 켜져 있어요").transition(.scale(scale: 0.8).combined(with: .opacity))
                }
            }
            if !trusted { cap("켜면 여기가 바로 바뀌어요.").padding(.top, 12) }
        }
    }

    // 3. 모델 연결
    private var connect: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("어떤 AI로 고칠까요?")
            sub("키는 이 맥의 키체인에만 저장돼요.")
            SegmentTabs(selection: $model.provider, items: [(.openai, "OpenAI API 키"), (.openrouter, "OpenRouter")])
                .padding(.bottom, 18)
                .onChange(of: model.provider) { _, _ in model.check = .unchecked }
            if model.provider == .openai {
                FieldBox { SecureField("", text: $model.openaiKey, prompt: Text("OpenAI API 키 (sk-...)")) }
                    .onChange(of: model.openaiKey) { _, _ in model.check = .unchecked }
                    .padding(.bottom, 8)
                HStack(spacing: 12) {
                    Link("키 만들기: platform.openai.com/api-keys", destination: URL(string: "https://platform.openai.com/api-keys")!)
                        .font(.system(size: 13)).foregroundStyle(Theme.accentC)
                    cap("ChatGPT 구독과 따로 결제돼요.")
                }
            } else {
                HStack(spacing: 12) {
                    Button(model.openrouterKey.isEmpty ? "OpenRouter로 로그인" : "다시 로그인") { model.signInOpenRouter() }
                        .buttonStyle(AccentButtonStyle())
                    cap("브라우저에서 로그인하면 키가 자동으로 들어와요.")
                }
                .padding(.bottom, 12)
                FieldBox { SecureField("", text: $model.openrouterKey, prompt: Text("또는 키 붙여 넣기 (sk-or-...)")) }
                    .onChange(of: model.openrouterKey) { _, _ in model.check = .unchecked }
                    .padding(.bottom, 8)
                Link("키 만들기: openrouter.ai/settings/keys", destination: URL(string: "https://openrouter.ai/settings/keys")!)
                    .font(.system(size: 13)).foregroundStyle(Theme.accentC)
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
            .padding(.top, 18)
            .onChange(of: model.openaiModel) { _, _ in model.check = .unchecked }
            .onChange(of: model.openrouterModel) { _, _ in model.check = .unchecked }
            DataNoticeBox(provider: model.provider, showPolicy: false).padding(.top, 10)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Button("키 확인") { model.checkKey() }.buttonStyle(PlainButtonStyle2())
                    .disabled(!model.hasKey || model.check == .checking)
                CheckStatus(check: model.check)
                    .id(model.check)
                    .transition(reduceMotion ? .identity : .scale(scale: 0.8).combined(with: .opacity))
            }
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6), value: model.check)
            .padding(.top, 18)
            if !model.status.isEmpty { cap(model.status).padding(.top, 8) }
        }
    }

    // 4. 보안: 선이 이 맥에서 제공사로 그려집니다
    private var security: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("글은 이렇게 가요")
            HStack(alignment: .center, spacing: 0) {
                node("desktopcomputer", "이 맥", "키체인에 키 보관")
                ZStack(alignment: .top) {
                    GeometryReader { g in
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: 30))
                            p.addLine(to: CGPoint(x: g.size.width - 6, y: 30))
                        }
                        .trim(from: 0, to: reduceMotion ? 1 : flowDrawn)
                        .stroke(Theme.accentC, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        Image(systemName: "arrowtriangle.right.fill").font(.system(size: 10)).foregroundStyle(Theme.accentC)
                            .position(x: g.size.width - 5, y: 30).opacity(reduceMotion || flowDrawn >= 1 ? 1 : 0)
                    }
                    Text("단축키를 누를 때, 그 글만").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accentC)
                }
                .frame(height: 60).padding(.bottom, 26)
                node("globe", model.provider.displayName, "고른 곳")
            }
            .onAppear {
                flowDrawn = 0
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.9).delay(0.2)) { flowDrawn = 1 }
            }
            Text("중간에 거치는 \(Brand.name) 서버 — 없음")
                .font(.system(size: 13)).foregroundStyle(Theme.ink2C)
                .frame(maxWidth: .infinity).padding(.vertical, 7)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.pendingDot, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .padding(.top, 6).padding(.bottom, 20)
            VStack(alignment: .leading, spacing: 10) {
                secRow("keyboard", "단축키를 누를 때만 읽어요. 평소 타이핑은 읽지도 보내지도 않아요.")
                secRow("key", "API 키는 이 맥의 키체인에만 있어요.")
                secRow("lock", "비밀번호 칸과 보안 입력 중에는 읽지 않아요.")
            }
            .padding(.bottom, 18)
            DataNoticeBox(provider: model.provider)
        }
    }

    private func node(_ symbol: String, _ name: String, _ small: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 24, weight: .light)).foregroundStyle(Theme.inkC)
                .frame(width: 56, height: 56).background(RoundedRectangle(cornerRadius: 14).fill(Theme.iconTile))
            Text(name).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.inkC)
            Text(small).font(.system(size: 12)).foregroundStyle(Theme.ink2C)
        }
        .frame(width: 120)
    }

    private func secRow(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(Theme.accentC).frame(width: 20)
            Text(text).font(.system(size: 14)).foregroundStyle(Theme.inkC).fixedSize(horizontal: false, vertical: true)
        }
    }

    // 5. 써 보기: 보상처럼
    private var tryIt: some View {
        VStack(alignment: .leading, spacing: 0) {
            title(allGood ? "준비됐어요. 직접 해 보세요" : "거의 다 됐어요")
            HStack(spacing: 22) {
                if trusted { StatusLine(kind: .ok, text: "손쉬운 사용 켜짐") }
                else { StatusLine(kind: .pending, text: "손쉬운 사용이 꺼져 있어요", action: ("→ 2단계", { go(1) })) }
                if model.check == .ok { StatusLine(kind: .ok, text: "모델 연결 확인됨") }
                else { StatusLine(kind: .pending, text: "모델 연결을 아직 확인하지 않았어요", action: ("→ 3단계", { go(2) })) }
            }
            .padding(.bottom, 24)
            HStack(spacing: 6) {
                Text("아래 글을 클릭하고").font(.system(size: 16))
                ForEach(Array(model.hotKey.parts.enumerated()), id: \.offset) { KeyCap(text: $0.element, large: true) }
                Text("를 눌러 보세요.").font(.system(size: 16))
            }
            .foregroundStyle(Theme.inkC).padding(.bottom, 12)
            TextEditor(text: $tryText)
                .font(.system(size: 18))
                .lineSpacing(4)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 12).padding(.vertical, 12)
                .frame(height: 150)
                .background(RoundedRectangle(cornerRadius: 10).fill(.white))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.accentC, lineWidth: 1))
                .shadow(color: Theme.accentTintC, radius: 4)
            cap("틀린 곳이 몇 군데 있어요. 패널이 뜨면 Tab으로 넣고, 한 번 더 누르면 AI 정제본도 볼 수 있어요.").padding(.top, 10)
            if !allGood {
                NoticeBox(headline: "위에서 끝나지 않은 항목을 마치기 전에는 단축키가 동작하지 않아요.",
                          detail: "‘나중에 마저 하기’를 누르면 다음 실행 때 이 안내가 다시 열려요. 메뉴바 → 처음 안내…에서도 열 수 있어요.")
                    .padding(.top, 16)
            }
        }
    }
}
