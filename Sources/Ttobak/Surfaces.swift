import SwiftUI

// 처음 안내·설정의 겉모양(유리 디자인 '깊은 쪽빛', glass-tokens.md)은 모두 여기서 정합니다.
// 화면 코드는 구조만 갖고, 바탕·유리·버튼·태그·글자 역할은 아래를 통해서만 씁니다.
// (떠 있는 교정 패널은 불투명 흰색 그대로이며 Theme.swift의 값을 씁니다.)

enum Surface {
    // MARK: 색 (쪽빛 한 색과 그 짙은 쪽·옅은 쪽, 흰색, 회색)
    static let deep = Color(red: 0x12 / 255, green: 0x20 / 255, blue: 0x51 / 255)
    static let deep2 = Color(red: 0x25 / 255, green: 0x43 / 255, blue: 0x9F / 255)
    static let mist = Color(red: 0x9A / 255, green: 0xAA / 255, blue: 0xE9 / 255)
    static let page = Color(red: 0xF6 / 255, green: 0xF7 / 255, blue: 0xFB / 255)
    static let hairline = Color(red: 0xEC / 255, green: 0xED / 255, blue: 0xF1 / 255)
    static let fieldStroke = Color(red: 0xDF / 255, green: 0xE2 / 255, blue: 0xEA / 255)
    static let subline = Color(red: 0x4A / 255, green: 0x58 / 255, blue: 0x89 / 255)
    static let tint = Theme.accentC.opacity(0.11)
    static let wash = Theme.accentC.opacity(0.055)

    /// 미리보기 그림(TTOBAK_GALLERY)에서는 화면 합성에 기대는 유리·재질 대신 칠한 유리를 씁니다.
    static var paintedGlassOnly = false

    // MARK: 글자 역할
    enum TextRole { case headline, subline, settingsTitle, rowTitle, rowSub, cardTitle, body, caption, label }
    static func font(_ t: TextRole) -> Font {
        switch t {
        case .headline: return .system(size: 34, weight: .bold)
        case .subline: return .system(size: 14.5)
        case .settingsTitle: return .system(size: 22, weight: .bold)
        case .rowTitle: return .system(size: 15, weight: .semibold)
        case .rowSub: return .system(size: 12.5)
        case .cardTitle: return .system(size: 13, weight: .semibold)
        case .body: return .system(size: 13.5)
        case .caption: return .system(size: 12)
        case .label: return .system(size: 12, weight: .semibold)
        }
    }
}

extension View {
    func textRole(_ t: Surface.TextRole, color: Color? = nil) -> some View {
        let c: Color = color ?? {
            switch t {
            case .headline: return Surface.deep
            case .subline: return Surface.subline
            case .settingsTitle: return .white
            case .rowTitle, .rowSub: return .white
            case .cardTitle, .body: return Theme.inkC
            case .caption, .label: return Theme.ink2C
            }
        }()
        return font(Surface.font(t)).foregroundStyle(c)
    }
}

// MARK: - 바탕

/// 처음 안내의 바탕: 짙은 쪽빛 → 쪽빛 → 옅은 쪽빛, 아래 흰 지평선, 오른쪽 위 은은한 빛.
struct DeepField: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                LinearGradient(stops: [
                    .init(color: Surface.deep, location: 0), .init(color: Surface.deep2, location: 0.30),
                    .init(color: Theme.accentC, location: 0.60), .init(color: Surface.mist, location: 1.0),
                ], startPoint: .top, endPoint: .bottom)
                // 흰 지평선: 가로 125% × 세로 82% 타원, 중심 (50%, 124%)
                Color.clear.modifier(HorizonFill(w: w, h: h))
                // 은은한 빛
                Ellipse()
                    .fill(RadialGradient(colors: [.white.opacity(0.10), .white.opacity(0)], center: .center,
                                         startRadius: 0, endRadius: max(w * 0.45, h * 0.40)))
                    .frame(width: w * 0.9, height: h * 0.8)
                    .position(x: w * 0.82, y: h * 0.26)
            }
        }
        .ignoresSafeArea()
    }
}

/// 지평선 타원을 정확히 그리기: 반지름 비율대로 흰색 43%까지 꽉, 64%에서 투명.
private struct HorizonFill: ViewModifier {
    let w: CGFloat, h: CGFloat
    func body(content: Content) -> some View {
        Canvas { ctx, size in
            let rx = w * 1.25, ry = h * 0.82          // 타원 반지름 (CSS ellipse 125% 82%)
            let center = CGPoint(x: w * 0.5, y: h * 1.24)
            ctx.translateBy(x: center.x, y: center.y)
            ctx.scaleBy(x: 1, y: ry / rx)
            let g = Gradient(stops: [
                .init(color: .white, location: 0), .init(color: .white, location: 0.43),
                .init(color: .white.opacity(0), location: 0.64), .init(color: .white.opacity(0), location: 1),
            ])
            ctx.fill(Path(ellipseIn: CGRect(x: -rx, y: -rx, width: rx * 2, height: rx * 2)),
                     with: .radialGradient(g, center: .zero, startRadius: 0, endRadius: rx))
        }
        .frame(width: w, height: h)
        .position(x: w / 2, y: h / 2)
    }
}

/// 설정 창의 바탕: 위쪽만 쪽빛 띠 (deep 0 → accent 150 → mist 230 → page 300~).
struct SettingsBand: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(stops: [
                .init(color: Surface.deep, location: 0), .init(color: Theme.accentC, location: 150.0 / 300),
                .init(color: Surface.mist, location: 230.0 / 300), .init(color: Surface.page, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(height: 300)
            Surface.page
        }
        .ignoresSafeArea()
    }
}

// MARK: - 유리

enum GlassKind {
    case onDeep        // 짙은 바탕 위 (처음 안내 스테이지, 고른 줄)
    case onLight       // 밝은 바탕 위 (설정 카드)
    case pill          // 띠 위 상태 알약
}

/// 유리 판. macOS 26은 Liquid Glass, 14–15는 재질 + 흰 테두리, '투명도 줄이기'를 켜면 불투명.
struct GlassBackground: ViewModifier {
    let kind: GlassKind
    let radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content.background {
            if reduceTransparency {
                shape.fill(kind == .onLight ? AnyShapeStyle(Color.white) : AnyShapeStyle(Surface.deep2))
                    .overlay(shape.strokeBorder(.white.opacity(kind == .onLight ? 0.9 : 0.3), lineWidth: 1))
            } else if !Surface.paintedGlassOnly, #available(macOS 26.0, *) {
                Color.clear
                    .glassEffect(kind == .onLight ? .regular.tint(.white.opacity(0.66)) : .regular.tint(.white.opacity(0.10)),
                                 in: shape)
            } else if !Surface.paintedGlassOnly {
                shape.fill(kind == .onLight ? .regularMaterial : .ultraThinMaterial)
                    .overlay(shape.fill(kind == .onLight ? Color.white.opacity(0.45) : Color.white.opacity(0.06)))
                    .overlay(shape.strokeBorder(.white.opacity(kind == .onLight ? 0.9 : 0.3), lineWidth: 1))
            } else {
                painted(shape)
            }
        }
        .shadow(color: shadowColor, radius: shadowRadius, y: shadowY)
    }

    @ViewBuilder private func painted(_ shape: RoundedRectangle) -> some View {
        switch kind {
        case .onLight:
            shape.fill(Color.white.opacity(0.80))
                .overlay(shape.strokeBorder(.white.opacity(0.9), lineWidth: 1))
        case .onDeep:
            shape.fill(LinearGradient(colors: [.white.opacity(0.24), .white.opacity(0.08)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(shape.strokeBorder(.white.opacity(0.30), lineWidth: 1))
                .overlay(alignment: .top) {
                    shape.stroke(.white.opacity(0.5), lineWidth: 1).mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center))
                }
        case .pill:
            shape.fill(Color.white.opacity(0.18)).overlay(shape.strokeBorder(.white.opacity(0.30), lineWidth: 1))
        }
    }

    private var shadowColor: Color {
        switch kind {
        case .onDeep: return Surface.deep.opacity(0.28)
        case .onLight: return Surface.deep2.opacity(0.12)
        case .pill: return .clear
        }
    }
    private var shadowRadius: CGFloat { kind == .pill ? 0 : (kind == .onDeep ? 25 : 18) }
    private var shadowY: CGFloat { kind == .pill ? 0 : (kind == .onDeep ? 24 : 16) }
}

extension View {
    func glass(_ kind: GlassKind, radius: CGFloat) -> some View { modifier(GlassBackground(kind: kind, radius: radius)) }

    /// 유리 안의 불투명 흰 판 (입력칸, 데모 창, 목록). 글자 13pt 미만은 늘 이 위에.
    func whitePlate(radius: CGFloat, stroke: Bool = false, floating: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(shape.fill(.white))
            .overlay(shape.strokeBorder(stroke ? Surface.fieldStroke : .clear, lineWidth: 1))
            .shadow(color: .black.opacity(floating ? 0.18 : 0), radius: floating ? 13 : 0, y: floating ? 10 : 0)
    }
}

// MARK: - 버튼

/// 큰 알약 (창마다 하나): 처음 안내 [다음 →], 설정 [저장].
struct PillButtonStyle: ButtonStyle {
    var height: CGFloat = 54
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: height > 44 ? 17 : 15, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.leading, height > 44 ? 30 : 22).padding(.trailing, height > 44 ? 24 : 18)
            .frame(height: height)
            .background(Capsule().fill(LinearGradient(colors: [Surface.deep2, Surface.deep], startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
            .shadow(color: Surface.deep.opacity(0.34), radius: 13, y: 12)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

/// 카드 안의 주 버튼 (키 확인). 짙은 유리 위에서는 흰 바탕 + 쪽빛 글자.
struct CapsulePrimaryStyle: ButtonStyle {
    var onDeep = false
    var height: CGFloat = 30
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: height > 32 ? 14 : 13, weight: .medium))
            .foregroundStyle(onDeep ? Theme.accentC : .white)
            .padding(.horizontal, height > 32 ? 20 : 16).frame(height: height)
            .background(Capsule().fill(onDeep ? AnyShapeStyle(Color.white)
                                       : AnyShapeStyle(LinearGradient(colors: [Color(red: 76 / 255, green: 109 / 255, blue: 218 / 255), Theme.accentC],
                                                                      startPoint: .top, endPoint: .bottom))))
            .shadow(color: (onDeep ? Color.black : Theme.accentC).opacity(0.2), radius: 4, y: 2)
            .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
    }
}

/// 보조 버튼 (다시 로그인, 단축키 바꾸기, 바꾸기…).
struct CapsuleSecondaryStyle: ButtonStyle {
    enum Place { case light, inField, onDeep }
    var place: Place = .light
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(place == .onDeep ? .white : (place == .inField ? Theme.accentC : Theme.inkC))
            .padding(.horizontal, 14).frame(height: 30)
            .background(Capsule().fill(place == .onDeep ? Color.white.opacity(0.20)
                                       : (place == .inField ? Surface.wash : Color.black.opacity(0.05))))
            .overlay(Capsule().strokeBorder(place == .onDeep ? Color.white.opacity(0.28) : .clear, lineWidth: 1))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
    }
}

/// 글자 버튼 (나중에 마저 하기, 처음 안내 다시 보기).
struct TextButtonStyle: ButtonStyle {
    var onDeep = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .foregroundStyle(onDeep ? Color.white.opacity(0.72) : Theme.ink2C)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

// MARK: - 작은 부품

/// 태그: 추천 = 옅은 칩, 무료 = 꽉 찬 쪽빛, 기록·학습 가능 = 테두리.
struct Tag: View {
    enum Kind { case recommended, free, logs }
    let kind: Kind
    var text: String {
        switch kind { case .recommended: return "추천"; case .free: return "무료"; case .logs: return DataNotice.freeTag }
    }
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(kind == .free ? .white : Theme.accentC)
            .padding(.horizontal, 7).frame(height: 19)
            .background(Capsule().fill(kind == .free ? Theme.accentC : (kind == .recommended ? Surface.tint : .clear)))
            .overlay(Capsule().strokeBorder(kind == .logs ? Theme.accentC.opacity(0.45) : .clear, lineWidth: 1))
            .fixedSize()
    }
}

/// 처음 안내 위쪽의 진행 막대 5칸.
struct ProgressDashes: View {
    let count: Int
    let current: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == current ? Color.white : Color.white.opacity(i < current ? 0.62 : 0.32))
                    .frame(width: i == current ? 36 : 20, height: 4)
            }
        }
    }
}

/// 큰 키 모양 (처음 안내 34pt, 설정 40pt). 녹화 중 = 쪽빛 테 + halo, 빈 자리 = 점선.
struct BigKeyCap: View {
    let text: String
    var size: CGFloat = 34
    var pressed = false
    var ringed = false
    var placeholder = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let border = Color(nsColor: Theme.keyBorder)
        Text(text)
            .font(.system(size: size * 0.45, weight: .medium, design: .monospaced))
            .foregroundStyle(pressed ? .white : (placeholder ? Theme.accentC : Theme.inkC))
            .frame(minWidth: size).frame(height: size)
            .padding(.horizontal, text.count > 1 ? 9 : 0)
            .background {
                if placeholder {
                    shape.fill(Surface.wash).overlay(shape.strokeBorder(Theme.accentC, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                } else if pressed {
                    shape.fill(Theme.accentC)
                } else {
                    ZStack {
                        shape.fill(ringed ? Theme.accentC : border).offset(y: 1.5)
                        shape.fill(.white).overlay(shape.strokeBorder(ringed ? Theme.accentC : border, lineWidth: 1))
                    }
                }
            }
            .overlay { if ringed { shape.inset(by: -3.5).stroke(Surface.tint, lineWidth: 3.5) } }
            .shadow(color: Surface.deep.opacity(pressed || placeholder ? 0 : 0.10), radius: 4, y: 3)
            .offset(y: pressed ? 2 : 0)
    }
}

/// 짙은 유리 위의 아이콘 칸 (왼쪽 줄).
struct IconTile: View {
    let symbol: String
    var onDeep = true
    var size: CGFloat = 38
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(onDeep ? .white : Theme.accentC)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(onDeep ? Color.white.opacity(0.14) : Surface.wash))
    }
}

// MARK: - 창 틀

enum WindowChrome {
    /// 바탕이 제목 막대 밑까지 깔리는 유리 창: 제목 막대 투명·제목 숨김, 바탕을 끌어 옮기기.
    static func apply(_ w: NSWindow, title: String, size: CGSize) {
        w.title = title
        w.styleMask = [.titled, .closable, .fullSizeContentView]
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.appearance = NSAppearance(named: .aqua)
        // 바탕이 제목 막대까지 덮으므로 창 전체 = 디자인 크기
        w.setFrame(NSRect(origin: w.frame.origin, size: size), display: false)
        w.contentMinSize = size
        w.contentMaxSize = size
    }
}
