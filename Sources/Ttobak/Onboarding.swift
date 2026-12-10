import AppKit
import SwiftUI
import TtobakCore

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

/// 1단계 스테이지 안: '메모' 창, 그 아래 진짜 패널, 아래 가운데 누르는 키.
struct DemoStage: View {
    let hotKey: HotKeySpec
    let frame: DemoFrame

    var body: some View {
        ZStack(alignment: .topLeading) {
            memo.padding(16)
            if let p = frame.panel {
                PanelCardView(content: p, key: frame.panelKey, hotKey: hotKey.display)
                    .frame(width: Theme.panelWidth)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.panelCornerRadius))
                    .shadow(color: Color(red: 15 / 255, green: 25 / 255, blue: 60 / 255).opacity(0.24), radius: 17, y: 14)
                    .offset(x: 30, y: 134)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: -6)),
                                            removal: .opacity.combined(with: .scale(scale: 0.97, anchor: .top))))
                    .zIndex(2)
            }
            hud.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 16).zIndex(3)
        }
    }

    private var memo: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { _ in Circle().fill(Color(red: 0xDC / 255, green: 0xDD / 255, blue: 0xE2 / 255)).frame(width: 8, height: 8) }
                Spacer()
                Text("메모").font(.system(size: 11.5)).foregroundStyle(Theme.ink2C).padding(.trailing, 30)
                Spacer()
            }
            .padding(.horizontal, 10).frame(height: 28)
            .overlay(alignment: .bottom) { Rectangle().fill(Color(red: 0xF0 / 255, green: 0xF0 / 255, blue: 0xF2 / 255)).frame(height: 1) }
            HStack(alignment: .top, spacing: 0) {
                (Text(frame.field) + Text(frame.caret ? "" : ""))
                    .font(.system(size: 14.5)).foregroundStyle(Theme.inkC).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                if frame.caret { Rectangle().fill(Theme.accentC).frame(width: 1.5, height: 17).padding(.leading, 1).padding(.top, 2) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 8).fill(frame.flash ? Theme.accentC.opacity(0.16) : .white))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.accentC, lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 8).inset(by: -3).stroke(Surface.tint, lineWidth: 3))
            .padding(.horizontal, 14).padding(.top, 12)
            Spacer(minLength: 0)
        }
        .frame(height: 126)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white))
        .shadow(color: Surface.deep.opacity(0.18), radius: 13, y: 10)
    }

    private var hud: some View {
        HStack(spacing: 6) {
            if frame.caption == 3 {
                BigKeyCap(text: "Tab", pressed: frame.tabDown)
            } else {
                ForEach(Array(hotKey.parts.enumerated()), id: \.offset) { BigKeyCap(text: $0.element, pressed: frame.hotKeyDown) }
            }
            let label = ["", "교정", "AI 정제", "넣었어요"][frame.caption]
            if !label.isEmpty {
                Text(label).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    .frame(minWidth: 90, alignment: .leading).padding(.leading, 8)
            }
        }
    }
}

/// 미리보기·README용: 깊은 쪽빛 바탕 위 유리 스테이지 하나에 데모 한 장면.
struct DemoView: View {
    let hotKey: HotKeySpec
    var fixedFrame: DemoFrame
    var body: some View {
        DemoStage(hotKey: hotKey, frame: fixedFrame)
            .frame(width: 506, height: 340)
            .glass(.onDeep, radius: 24)
            .padding(24)
            .background(LinearGradient(colors: [Surface.deep2, Theme.accentC], startPoint: .top, endPoint: .bottom))
    }
}

// MARK: - 처음 안내 (유리 · 깊은 쪽빛)

/// 왼쪽 줄 한 칸: 아이콘 칸 + 굵은 한 줄 + 작은 한 줄. 지금 보고 있는 줄만 유리가 깔립니다.
struct GuideRow: View {
    let symbol: String
    let title: String
    let sub: String
    var on = false
    var done = false
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: done ? "checkmark" : symbol)
                .font(.system(size: 17, weight: done ? .bold : .medium))
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(done ? Color.white : Color.white.opacity(0.14)))
                .foregroundStyle(done ? Theme.accentC : .white)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Surface.font(.rowTitle))
                Text(sub).font(Surface.font(.rowSub)).opacity(0.85)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(on || done ? Color.white : Color.white.opacity(0.66))
        .padding(.vertical, 13).padding(.horizontal, 16)
        .background { if on { Color.clear.glass(.onDeep, radius: 18) } }
        .contentShape(Rectangle())
    }
}

struct OnboardingView: View {
    @ObservedObject var model: SettingsModel
    var finish: (_ complete: Bool) -> Void
    var demoFrame: DemoFrame? = nil                  // 미리보기 그림용
    var trustedOverride: Bool? = nil                 // 미리보기 그림용
    var triedOverride: Set<String>? = nil            // 미리보기 그림용
    var staleOverride: Bool? = nil                   // 미리보기 그림용
    var removalOverride: Removal? = nil              // 미리보기 그림용
    var prompts: TonePrompts = .shared
    /// 업데이트 뒤 ‘예전 권한 지우기’의 진행.
    enum Removal { case idle, running, done, failed }
    @State private var removalLive: Removal = .idle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var trustedLive = AXIsProcessTrusted()
    @State private var tryText = DemoScript.source
    @State private var tried: Set<String> = []
    @State private var frame = DemoScript.frames()[0]
    @State private var loop: Task<Void, Never>?
    @State private var phase = 0                     // 2·4단계 그림의 반복 장면
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private let phaseTimer = Timer.publish(every: 1.4, on: .main, in: .common).autoconnect()
    private let count = 6

    private var step: Int { model.onboardingStep }
    private var trusted: Bool { trustedOverride ?? trustedLive }
    private var removal: Removal { removalOverride ?? removalLive }
    /// 업데이트해서 목록의 또박이 예전 버전의 것인 상황.
    private var stale: Bool { !trusted && (staleOverride ?? (trustedOverride == nil && Permission.isStale)) }
    private var needsRemoval: Bool { stale && (removal == .idle || removal == .running) }
    private var allGood: Bool { trusted && model.check == .ok }
    private var triedSet: Set<String> { triedOverride ?? tried }
    private var motion: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.3) }
    private var shown: DemoFrame { demoFrame ?? (reduceMotion ? DemoScript.still : frame) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            DeepField()
            topBar
            HStack(alignment: .center, spacing: 32) {
                left.frame(width: 270)
                stage.frame(width: 506, height: 340)
            }
            .padding(.leading, 56).padding(.top, 70)
            foot
        }
        .frame(width: Theme.onboardingSize.width, height: Theme.onboardingSize.height)
        .ignoresSafeArea()
        .environment(\.colorScheme, .light)
        .tint(Theme.accentC)
        .onReceive(timer) { _ in
            let t = AXIsProcessTrusted()
            if t != trustedLive {
                withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7)) { trustedLive = t }
            }
        }
        .onReceive(phaseTimer) { _ in
            guard demoFrame == nil, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.45)) { phase = (phase + 1) % 4 }
        }
        .onReceive(NotificationCenter.default.publisher(for: Coordinator.tryProgress)) { n in
            guard step == count - 1, let e = n.userInfo?["event"] as? String else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.6)) { _ = tried.insert(e) }
        }
        .onAppear(perform: startDemo)
        .onDisappear { loop?.cancel(); loop = nil }
    }

    private func go(_ i: Int) { withAnimation(motion) { model.onboardingStep = max(0, min(count - 1, i)) } }

    // MARK: 틀

    private var topBar: some View {
        ZStack {
            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { i in
                    Button { go(i) } label: {
                        Capsule().fill(i == step ? Color.white : Color.white.opacity(i < step ? 0.62 : 0.32))
                            .frame(width: i == step ? 36 : 20, height: 4)
                            .padding(.vertical, 6).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(i + 1)단계")
                }
            }
            HStack {
                Spacer()
                Button("나중에 마저 하기") { finish(allGood) }.buttonStyle(TextButtonStyle(onDeep: true))
                    .padding(.horizontal, 8).padding(.vertical, 4)
            }
            .padding(.trailing, 18)
        }
        .frame(height: 20).padding(.top, 16)
    }

    private var foot: some View {
        VStack {
            Spacer()
            HStack(alignment: .bottom, spacing: 18) {
                AppIconView(size: 56).padding(.bottom, 2)
                VStack(alignment: .leading, spacing: 6) {
                    Text(headline).font(Surface.font(.headline)).tracking(-0.8).foregroundStyle(Surface.deep)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Text(subline).font(Surface.font(.subline)).foregroundStyle(Surface.subline)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                .id(step)
                .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(x: 12)))
                Spacer(minLength: 12)
                pill
            }
            .padding(.leading, 56).padding(.trailing, 40).padding(.bottom, 32)
        }
    }

    @ViewBuilder private var pill: some View {
        switch step {
        case 1 where needsRemoval:
            Button { removeOldEntry() } label: { pillLabel("예전 권한 지우기", "trash") }
                .buttonStyle(PillButtonStyle()).keyboardShortcut(.defaultAction).disabled(removal == .running)
        case 1 where !trusted:
            Button { Permission.request() } label: { pillLabel("권한 설정 열기", "arrow.up.forward") }
                .buttonStyle(PillButtonStyle()).keyboardShortcut(.defaultAction)
        case count - 1:
            if allGood {
                Button { finish(true) } label: { pillLabel("시작하기", "checkmark") }.buttonStyle(PillButtonStyle())
            } else {
                Button { go(trusted ? 2 : 1) } label: { pillLabel(trusted ? "3단계로" : "2단계로", "arrow.right") }
                    .buttonStyle(PillButtonStyle())
            }
        default:
            Button { go(step + 1) } label: { pillLabel("다음", "arrow.right") }
                .buttonStyle(PillButtonStyle()).keyboardShortcut(.defaultAction)
        }
    }

    private func pillLabel(_ t: String, _ symbol: String) -> some View {
        HStack(spacing: 10) { Text(t); Image(systemName: symbol).font(.system(size: 17, weight: .semibold)) }
    }

    private var headline: String {
        switch step {
        case 0: return "단축키 한 번이면 고쳐져요"
        case 1:
            if trusted { return "권한이 켜져 있어요" }
            if !stale { return "‘손쉬운 사용’을 켜 주세요" }
            return removal == .done ? "지웠어요. 이제 다시 켜 주세요" : "업데이트하면 권한을 다시 줘야 해요"
        case 2: return "어떤 AI로 고칠까요?"
        case 3: return "글은 이렇게 가요"
        case 4: return "AI 정제는 어떤 말투로?"
        default: return allGood ? (triedSet.contains("apply") ? "잘했어요. 이제 어디서든요" : "준비됐어요. 직접 해 보세요") : "거의 다 됐어요"
        }
    }

    private var subline: String {
        switch step {
        case 0: return "어느 앱에서든 글을 쓰다가 \(model.hotKey.display). 바로 아래에 고친 글이 떠요."
        case 1:
            if stale && removal == .done { return "‘권한 설정 열기’를 누르고 목록에서 \(Brand.name)을 켜 주세요." }
            if stale { return "목록에 \(Brand.name)이 켜져 있어도 예전 버전의 것이에요. \(Brand.name)을 고르고 [−]로 지운 뒤, 다시 켜 주세요." }
            return "다른 앱의 입력창을 읽고 고친 글을 넣으려면 필요해요. 단축키를 누를 때만 읽어요."
        case 2: return "키는 이 맥의 키체인에만 저장돼요. \(Brand.name) 서버는 없어요."
        case 3: return "단축키를 누를 때만 읽어요. 평소 타이핑은 읽지도 보내지도 않아요."
        case 4: return "한 번 더 누를 때 쓸 말투를 골라요. 패널에서 ← →로 그때그때 바꿀 수도 있어요."
        default:
            return allGood ? "오른쪽 글을 클릭하고 \(model.hotKey.display)를 눌러 보세요. Tab으로 넣으면 끝이에요."
                           : "끝나지 않은 단계를 마치면 단축키가 동작해요. ‘나중에 마저 하기’로 닫아도 다음에 여기서 다시 열려요."
        }
    }

    @ViewBuilder private var left: some View {
        Group {
            switch step {
            case 0: usageRows
            case 1:
                if needsRemoval || (stale && removal == .failed) { removalRows } else { permissionRows }
            case 2: connectRows
            case 3: securityRows
            case 4: ToneList(model: model, onDeep: true)
            default: tryRows
            }
        }
        .id(step)
        .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(x: -10)))
    }

    @ViewBuilder private var stage: some View {
        ZStack {
            switch step {
            case 0: DemoStage(hotKey: model.hotKey, frame: shown)
            case 1:
                if needsRemoval || (stale && removal == .failed) { removalStage } else { permissionStage }
            case 2: connectStage
            case 3: securityStage
            case 4: toneStage
            default: tryStage
            }
        }
        .frame(width: 506, height: 340)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .glass(.onDeep, radius: 24)
        .animation(motion, value: step)
    }

    // MARK: 1. 사용 방법

    private var usageRows: some View {
        let c = shown.caption
        return VStack(alignment: .leading, spacing: 6) {
            GuideRow(symbol: "keyboard", title: "글을 쓰다가 \(model.hotKey.display)", sub: "바로 아래에 고친 글이 떠요", on: c <= 1)
            GuideRow(symbol: "sparkles", title: "한 번 더 누르면 AI 정제", sub: "더 자연스럽게 다듬은 글", on: c == 2)
            GuideRow(symbol: "arrow.right.to.line", title: "Tab으로 입력창에 넣기", sub: "Esc는 그냥 닫기", on: c == 3)
            hotKeyChange.padding(.top, 8).padding(.leading, 16)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: c)
    }

    /// 1단계 왼쪽 아래: 단축키 바꾸기 (녹화 중, 겹침 안내 포함).
    private var hotKeyChange: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.recording {
                HStack(spacing: 10) {
                    Text("새 단축키를 누르세요… (Esc 취소)").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                    Button("취소") { model.stopRecording(nil) }.buttonStyle(CapsuleSecondaryStyle(place: .onDeep))
                }
            } else if let p = model.pendingClash {
                Text("\(p.spec.display)는 macOS에서 ‘\(p.name)’에 쓰는 단축키예요. 그래도 쓰면 그 기능 대신 \(Brand.name)가 열려요.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("다시 고르기") { model.startRecording() }.buttonStyle(CapsulePrimaryStyle(onDeep: true))
                    Button("그래도 쓰기") { model.acceptClash() }.buttonStyle(CapsuleSecondaryStyle(place: .onDeep))
                }
            } else {
                Button("단축키 바꾸기") { model.startRecording() }.buttonStyle(CapsuleSecondaryStyle(place: .onDeep))
                if !model.hotKeyNote.isEmpty {
                    Text(model.hotKeyNote).font(.system(size: 12)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func startDemo() {
        guard demoFrame == nil, !reduceMotion, loop == nil else { return }
        let frames = DemoScript.frames()
        loop = Task { @MainActor in
            while !Task.isCancelled {
                for f in frames {
                    if Task.isCancelled { return }
                    if step == 0 { withAnimation(.easeOut(duration: 0.22)) { frame = f } }
                    try? await Task.sleep(nanoseconds: UInt64(f.duration * 1_000_000_000))
                }
            }
        }
    }

    // MARK: 2. 권한

    /// 그림의 스위치: 켜진 권한이면 늘 켜짐, 아니면 켜지는 모습을 되풀이.
    private var demoSwitchOn: Bool { trusted || (!reduceMotion && demoFrame == nil && phase >= 2) }

    private var permissionRows: some View {
        let p = trusted ? 3 : (demoFrame != nil || reduceMotion ? 1 : (phase < 2 ? 0 : (phase == 2 ? 1 : 2)))
        return VStack(alignment: .leading, spacing: 6) {
            GuideRow(symbol: "gearshape", title: "시스템 설정 열기", sub: "아래 버튼을 누르면 바로 열려요", on: p == 0, done: trusted)
            GuideRow(symbol: "switch.2", title: "\(Brand.name) 켜기", sub: "손쉬운 사용 목록에서 스위치를 켜요", on: p == 1, done: trusted)
            GuideRow(symbol: "arrow.uturn.backward", title: "돌아오기", sub: "켜지면 여기가 바로 바뀌어요", on: p == 2, done: trusted)
        }
    }

    private func removeOldEntry() {
        removalLive = .running
        Permission.removeOldEntry { ok in
            withAnimation(motion) { removalLive = ok ? .done : .failed }
        }
    }

    /// 업데이트 뒤: 예전 항목 지우기 → 설정 열기 → 다시 켜기.
    private var removalRows: some View {
        let failed = removal == .failed
        return VStack(alignment: .leading, spacing: 6) {
            GuideRow(symbol: "minus.circle", title: "예전 권한 지우기",
                     sub: failed ? "목록에서 \(Brand.name)을 고르고 [−]를 눌러요" : "아래 버튼이 \(Brand.name) 항목만 지워 줘요", on: true)
            GuideRow(symbol: "gearshape", title: "권한 설정 열기", sub: "지운 다음에 열어요", on: false)
            GuideRow(symbol: "switch.2", title: "\(Brand.name) 다시 켜기", sub: "켜지면 여기가 바로 바뀌어요", on: false)
            if failed {
                Text("자동으로 지우지 못했어요. 직접 지워 주세요.").font(.system(size: 12.5)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.top, 6)
            } else {
                Button("직접 지울게요 (설정 열기)") { Permission.openSettings() }
                    .buttonStyle(CapsuleSecondaryStyle(place: .onDeep)).padding(.horizontal, 16).padding(.top, 8)
            }
        }
    }

    /// 그림: 시스템 설정 목록에서 켜져 있는 또박을 고르고 아래의 [−]를 누르는 모습.
    private var removalStage: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.ink3C)
                Text("손쉬운 사용").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.inkC)
            }
            .padding(.bottom, 12)
            VStack(spacing: 0) {
                placeholderRow(width: 92)
                Divider().padding(.leading, 46)
                HStack(spacing: 12) {
                    AppIconView(size: 28)
                    Text(Brand.name).font(.system(size: 13.5, weight: .semibold))
                    numberDot("1")
                    Spacer()
                    Capsule().fill(Color.white.opacity(0.45)).frame(width: 38, height: 22)
                        .overlay(alignment: .trailing) { Circle().fill(.white).frame(width: 18, height: 18).padding(2) }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accentC))
                Divider().padding(.leading, 46)
                placeholderRow(width: 64)
                Divider()
                HStack(spacing: 4) {
                    Image(systemName: "plus").frame(width: 28, height: 24).foregroundStyle(Theme.ink2C)
                    Image(systemName: "minus").frame(width: 28, height: 24).foregroundStyle(Theme.accentC)
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.accentC, lineWidth: 2))
                    numberDot("2").padding(.leading, 4)
                    Spacer()
                }
                .font(.system(size: 13, weight: .bold))
                .padding(.horizontal, 8).padding(.vertical, 6)
            }
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.97, green: 0.97, blue: 0.98)))
            Spacer(minLength: 0)
            Text("켜져 있어 보여도 새 버전에는 적용되지 않아요.").font(.system(size: 12)).foregroundStyle(Theme.ink2C)
        }
        .padding(18)
        .frame(width: 420, height: 270)
        .whitePlate(radius: 16, floating: true)
    }

    private func numberDot(_ n: String) -> some View {
        Text(n).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accentC)
            .frame(width: 18, height: 18).background(Circle().fill(.white))
            .overlay(Circle().stroke(Theme.accentC, lineWidth: 1.5))
    }

    private var permissionStage: some View {
        ZStack {
            if trusted {
                VStack(spacing: 14) {
                    Image(systemName: "checkmark").font(.system(size: 34, weight: .bold)).foregroundStyle(Theme.accentC)
                        .frame(width: 76, height: 76).background(Circle().fill(.white))
                        .shadow(color: Surface.deep.opacity(0.25), radius: 12, y: 8)
                    Text("권한이 켜져 있어요").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                    Text("이제 다른 앱의 입력창에서도 단축키가 동작해요.").font(.system(size: 13)).foregroundStyle(.white.opacity(0.8))
                }
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.ink3C)
                        Text("손쉬운 사용").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.inkC)
                    }
                    .padding(.bottom, 4)
                    Text("아래 앱이 컴퓨터를 제어하도록 허용합니다.").font(.system(size: 12)).foregroundStyle(Theme.ink2C).padding(.bottom, 12)
                    VStack(spacing: 0) {
                        placeholderRow(width: 92)
                        Divider().padding(.leading, 46)
                        HStack(spacing: 12) {
                            AppIconView(size: 28)
                            Text(Brand.name).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Theme.inkC)
                            Spacer()
                            Capsule().fill(demoSwitchOn ? Theme.accentC : Color(white: 0.84)).frame(width: 38, height: 22)
                                .overlay(alignment: demoSwitchOn ? .trailing : .leading) {
                                    Circle().fill(.white).frame(width: 18, height: 18).padding(2)
                                        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                                }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 8).fill(phase >= 1 && demoFrame == nil && !reduceMotion ? Surface.wash : .clear))
                        Divider().padding(.leading, 46)
                        placeholderRow(width: 64)
                    }
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.97, green: 0.97, blue: 0.98)))
                    Spacer(minLength: 0)
                    Text("시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용").font(.system(size: 12)).foregroundStyle(Theme.ink2C)
                }
                .padding(18)
                .frame(width: 420, height: 270)
                .whitePlate(radius: 16, floating: true)
                .transition(.opacity)
            }
        }
    }

    /// 다른 앱 자리 (이름 없이 회색 막대만).
    private func placeholderRow(width: CGFloat) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.88)).frame(width: 28, height: 28)
            RoundedRectangle(cornerRadius: 3).fill(Color(white: 0.88)).frame(width: width, height: 9)
            Spacer()
            Capsule().fill(Color(white: 0.84)).frame(width: 38, height: 22)
                .overlay(alignment: .leading) { Circle().fill(.white).frame(width: 18, height: 18).padding(2) }
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
    }

    // MARK: 3. 모델 연결

    private var connectRows: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { pickProvider(model.lastDirect) } label: {
                GuideRow(symbol: "key", title: "API 키", sub: "OpenAI·Anthropic·Google·Grok", on: model.provider != .openrouter)
            }.buttonStyle(.plain)
            Button { pickProvider(.openrouter) } label: {
                GuideRow(symbol: "globe", title: "OpenRouter", sub: "브라우저로 로그인 · 무료 모델도 있어요", on: model.provider == .openrouter)
            }.buttonStyle(.plain)
            Text("둘 다 나중에 설정에서 바꿀 수 있어요.").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 16).padding(.top, 10)
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.shield.fill").font(.system(size: 11.5))
                Text(DataNotice.sendLine(model.provider)).font(.system(size: 11.5)).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white.opacity(0.75))
            .padding(.horizontal, 16).padding(.top, 4)
        }
    }

    private func pickProvider(_ p: Provider) {
        withAnimation(motion) { model.provider = p; model.check = .unchecked }
    }

    private var connectStage: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.provider != .openrouter {
                CompanyPicker(model: model, onDeep: true).padding(.bottom, 2)
                stageLabel("\(model.provider.displayName) API 키")
                keyField(text: model.keyBinding(model.provider), prompt: model.provider.keyPrompt, link: model.provider.keyPage)
                    .id(model.provider)
            } else {
                stageLabel("OpenRouter")
                HStack(spacing: 12) {
                    Button((model.keys[.openrouter] ?? "").isEmpty ? "브라우저로 로그인" : "다시 로그인") { model.signInOpenRouter() }
                        .buttonStyle(CapsulePrimaryStyle(onDeep: true, height: 38))
                    Text("로그인하면 키가 자동으로 들어와요.").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.8))
                }
                keyField(text: model.keyBinding(.openrouter), prompt: "또는 키 붙여 넣기 (sk-or-...)", link: Provider.openrouter.keyPage, height: 34)
            }
            HStack(spacing: 0) {
                Text("모델").font(.system(size: 12, weight: .semibold))
                Text(" · 100만 토큰당 입력 · 출력").font(.system(size: 12))
            }
            .foregroundStyle(.white.opacity(0.86)).padding(.top, 4)
            ModelPickerField(provider: model.provider, modelID: model.modelBinding(model.provider),
                             apiKey: model.keys[model.provider] ?? "", compact: true)
                .id(model.provider)
                .padding(.horizontal, 14).frame(height: 48)
                .whitePlate(radius: 11)
                .onChange(of: model.models) { _, _ in model.check = .unchecked }
            HStack(spacing: 12) {
                Button("키 확인") { model.checkKey() }
                    .buttonStyle(CapsulePrimaryStyle(onDeep: true, height: 38))
                    .disabled(!model.hasKey || model.check == .checking)
                CheckStatus(check: model.check, onDeep: true)
                    .id(model.check)
                    .transition(reduceMotion ? .identity : .scale(scale: 0.8).combined(with: .opacity))
            }
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6), value: model.check)
            .padding(.top, 8)
            Text(model.status.isEmpty ? "짧은 글 하나로 실제 요청을 보내 봐요." : model.status)
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.75)).lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.vertical, 22)
    }

    private func stageLabel(_ t: String) -> some View {
        Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.86)).padding(.top, 4)
    }

    private func keyField(text: Binding<String>, prompt: String, link: String, height: CGFloat = 40) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "lock").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.accentC)
            SecureField("", text: text, prompt: Text(prompt).foregroundStyle(Theme.ink3C))
                .textFieldStyle(.plain).font(.system(size: 13, design: .monospaced)).foregroundStyle(Theme.inkC)
                .onChange(of: text.wrappedValue) { _, _ in model.check = .unchecked }
            Link(destination: URL(string: link)!) {
                HStack(spacing: 3) { Text("키 만들기"); Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold)) }
            }
            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.accentC)
        }
        .padding(.horizontal, 12).frame(height: height)
        .whitePlate(radius: 11, stroke: true)
    }

    // MARK: 4. 보안

    private var securityRows: some View {
        VStack(alignment: .leading, spacing: 6) {
            GuideRow(symbol: "lock", title: "키는 이 맥의 키체인에만", sub: "다른 곳에 적어 두지 않아요")
            GuideRow(symbol: "keyboard", title: "단축키를 누를 때, 그 글만", sub: "평소 타이핑은 읽지도 보내지도 않아요", on: true)
            GuideRow(symbol: "eye.slash", title: "비밀번호 칸은 읽지 않아요", sub: "보안 입력 중에도 읽지 않아요")
        }
    }

    private var securityStage: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                node("desktopcomputer", "이 맥", "지금 쓰는 입력창", extra: "키체인에 키 보관")
                ZStack {
                    GeometryReader { g in
                        Path { p in p.move(to: CGPoint(x: 6, y: g.size.height / 2)); p.addLine(to: CGPoint(x: g.size.width - 6, y: g.size.height / 2)) }
                            .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        Text("그 글만").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.accentC)
                            .padding(.horizontal, 9).frame(height: 22).background(Capsule().fill(.white))
                            .shadow(color: Surface.deep.opacity(0.25), radius: 4, y: 2)
                            .position(x: chipX(g.size.width), y: g.size.height / 2)
                            .opacity(reduceMotion || demoFrame != nil || phase < 3 ? 1 : 0)
                    }
                    .frame(height: 30)
                    VStack(spacing: 2) {
                        Text("\(model.hotKey.display) 누를 때만").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                        Text("암호화된 연결(HTTPS)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.75))
                    }
                    .offset(y: 34)
                }
                node("cloud", model.provider.displayName, "내가 고른 곳")
            }
            .padding(.top, 34)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Image(systemName: "shippingbox").font(.system(size: 15))
                (Text("중간에 거치는 ") + Text("\(Brand.name) 서버").bold() + Text(" — 없음")).font(.system(size: 13.5))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18).frame(height: 38)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.8), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])))
            .padding(.bottom, 14)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.shield.fill").font(.system(size: 12))
                Text(DataNotice.policyLine(model.provider)).font(.system(size: 11.5)).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white.opacity(0.8))
            .padding(.horizontal, 6)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "arrow.down.circle").font(.system(size: 12))
                Text("앱을 켤 때와 하루 한 번 GitHub에서 새 버전과 말투 지시문을 받아요. 글과 키는 보내지 않고, 설정에서 끌 수 있어요. 지시문을 받으면 말투의 결과는 이 프로젝트 관리자가 바꿀 수 있어요.")
                    .font(.system(size: 11.5)).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white.opacity(0.8))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6).padding(.top, 6)
        }
        .padding(.horizontal, 24).padding(.bottom, 20)
    }

    private func chipX(_ w: CGFloat) -> CGFloat {
        if reduceMotion || demoFrame != nil { return w / 2 }
        let t = [0.18, 0.5, 0.82, 0.82][phase]
        return w * t
    }

    private func node(_ symbol: String, _ name: String, _ small: String, extra: String? = nil) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 22, weight: .regular)).foregroundStyle(Theme.accentC)
                .frame(width: 46, height: 46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Surface.wash))
                .padding(.bottom, 4)
            Text(name).font(.system(size: 14.5, weight: .bold)).foregroundStyle(Theme.inkC)
            Text(small).font(.system(size: 11.5)).foregroundStyle(Theme.ink2C)
            if let extra {
                HStack(spacing: 4) { Image(systemName: "lock"); Text(extra) }
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.accentC).padding(.top, 4)
            }
        }
        .frame(width: 150, height: 132)
        .whitePlate(radius: 18, floating: true)
    }

    // MARK: 5. 말투

    private var toneStage: some View {
        VStack(alignment: .leading, spacing: 10) {
            ToneBeforeAfter(tone: model.tone, custom: model.customTone, pack: prompts.current.pack)
                .animation(motion, value: model.tone)
            Spacer(minLength: 0)
            Text("원하는 말투가 없으면 직접 적어도 돼요.").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.85))
            CustomToneField(model: model)
            Text("예시는 미리 적어 둔 글이라, 지금은 아무것도 보내지 않아요.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
        }
        .padding(22)
    }

    // MARK: 6. 써 보기

    private var tryRows: some View {
        VStack(alignment: .leading, spacing: 6) {
            GuideRow(symbol: "wand.and.stars", title: "교정", sub: "\(model.hotKey.display)로 교정본 보기",
                     on: allGood && !triedSet.contains("correct"), done: triedSet.contains("correct"))
            GuideRow(symbol: "sparkles", title: "AI 정제", sub: "한 번 더 눌러 정제본 보기",
                     on: allGood && triedSet.contains("correct") && !triedSet.contains("refine"), done: triedSet.contains("refine"))
            GuideRow(symbol: "arrow.right.to.line", title: "넣기", sub: "Tab으로 이 칸에 넣기",
                     on: allGood && triedSet.contains("refine") && !triedSet.contains("apply"), done: triedSet.contains("apply"))
            VStack(alignment: .leading, spacing: 6) {
                if !trusted { linkLine("손쉬운 사용이 꺼져 있어요", "2단계로") { go(1) } }
                if model.check != .ok { linkLine("모델 연결을 아직 확인하지 않았어요", "3단계로") { go(2) } }
            }
            .padding(.horizontal, 16).padding(.top, 8)
        }
    }

    private func linkLine(_ text: String, _ link: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle().fill(.white.opacity(0.6)).frame(width: 6, height: 6)
                Text(text).foregroundStyle(.white.opacity(0.85))
                Text("→ \(link)").fontWeight(.semibold).foregroundStyle(.white).underline()
            }
            .font(.system(size: 12.5))
        }
        .buttonStyle(.plain)
    }

    private var tryStage: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                Text("아래 글을 클릭하고")
                ForEach(Array(model.hotKey.parts.enumerated()), id: \.offset) { BigKeyCap(text: $0.element, size: 26) }
                Text("를 눌러 보세요.")
            }
            .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
            TextEditor(text: $tryText)
                .font(.system(size: 17)).lineSpacing(4)
                .foregroundStyle(Theme.inkC)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 10).padding(.vertical, 12)
                .frame(maxHeight: .infinity)
                .whitePlate(radius: 14, floating: true)
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(triedSet.contains("apply") ? Theme.accentC : .clear, lineWidth: 1.5))
            Text("틀린 곳이 몇 군데 있어요. 패널이 뜨면 한 번 더 눌러 AI 정제본도 보고, Tab으로 넣어 보세요.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.78)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
    }
}
