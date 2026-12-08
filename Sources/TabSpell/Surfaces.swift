import SwiftUI

// 처음 안내·설정의 "겉모양"은 모두 여기서 정합니다. 화면 코드는 구조(무엇이 어디에)만 갖고,
// 바탕·카드·옆줄·글자 역할은 아래 토큰과 작은 그릇(container)을 통해서만 씁니다.
// 유리(glass) 디자인을 입힐 때는 이 파일의 값과 그릇만 바꾸면 됩니다.
// (떠 있는 교정 패널은 AppKit이라 Theme.swift의 패널 값을 씁니다.)

enum Surface {
    // 창 바탕: 지금은 흰색. 유리 시안에서는 쪽빛→흰색 그라데이션 등으로 바꿉니다.
    static let window: AnyShapeStyle = AnyShapeStyle(Color.white)
    // 처음 안내 옆줄
    static let sidebar: AnyShapeStyle = AnyShapeStyle(Theme.sideBackground)
    static let sidebarLine = Color(red: 0xEC / 255, green: 0xEC / 255, blue: 0xEE / 255)
    static let sidebarWidth: CGFloat = 230
    static let sidebarRowSelected: AnyShapeStyle = AnyShapeStyle(Color.white)

    /// 카드 종류별 모양.
    struct CardStyle {
        var fill: AnyShapeStyle
        var stroke: Color = .clear
        var strokeWidth: CGFloat = 0.5
        var radius: CGFloat
        var shadow: Color = .clear
        var shadowRadius: CGFloat = 0
    }
    enum Card {
        case group      // 설정 묶음, 단축키 줄, 모델 줄
        case stage      // 1단계 데모 무대
        case row        // 권한 그림 줄처럼 큰 한 줄
        case tile       // 보안 단계의 아이콘 칸
        case field      // 입력칸 (써 보기 칸, 데모 입력창)
        case outline    // 테두리만 있는 칸
    }
    static func style(_ c: Card) -> CardStyle {
        switch c {
        case .group:   return CardStyle(fill: AnyShapeStyle(Theme.groupBackground), radius: Theme.groupCornerRadius)
        case .stage:   return CardStyle(fill: AnyShapeStyle(Theme.groupBackground), radius: 14)
        case .row:     return CardStyle(fill: AnyShapeStyle(Theme.groupBackground), radius: 12)
        case .tile:    return CardStyle(fill: AnyShapeStyle(Theme.iconTile), radius: 14)
        case .field:   return CardStyle(fill: AnyShapeStyle(Color.white), stroke: Theme.accentC, strokeWidth: 1,
                                        radius: 10, shadow: Theme.accentTintC, shadowRadius: 4)
        case .outline: return CardStyle(fill: AnyShapeStyle(Color.clear), stroke: Theme.cardLine, strokeWidth: 1, radius: 10)
        }
    }

    /// 글자 역할.
    enum TextRole { case pageTitle, pageSubtitle, body, bodyStrong, caption, sectionHeader, sidebarItem, sidebarItemOn }
    static func font(_ t: TextRole) -> Font {
        switch t {
        case .pageTitle: return .system(size: 26, weight: .semibold)
        case .pageSubtitle: return .system(size: 15)
        case .body: return .system(size: 14)
        case .bodyStrong: return .system(size: 14, weight: .semibold)
        case .caption: return .system(size: 13)
        case .sectionHeader: return .system(size: 11.5, weight: .semibold)
        case .sidebarItem: return .system(size: 14)
        case .sidebarItemOn: return .system(size: 14, weight: .semibold)
        }
    }
    static func color(_ t: TextRole) -> Color {
        switch t {
        case .pageTitle, .body, .bodyStrong, .sidebarItemOn: return Theme.inkC
        case .pageSubtitle, .caption, .sectionHeader, .sidebarItem: return Theme.ink2C
        }
    }
}

extension View {
    /// 글자 역할 하나로 글꼴과 색을 함께.
    func textRole(_ t: Surface.TextRole) -> some View {
        font(Surface.font(t)).foregroundStyle(Surface.color(t))
    }

    /// 창 하나의 바탕 (처음 안내, 설정). 밝은 화면 고정 + 쪽빛 tint.
    func windowSurface() -> some View {
        background(Surface.window).environment(\.colorScheme, .light).tint(Theme.accentC)
    }

    /// 카드 바탕. 구조는 그대로, 모양만 Surface.style에서.
    func card(_ c: Surface.Card) -> some View {
        let s = Surface.style(c)
        return self
            .background(RoundedRectangle(cornerRadius: s.radius).fill(s.fill))
            .overlay(RoundedRectangle(cornerRadius: s.radius).stroke(s.stroke, lineWidth: s.strokeWidth))
            .shadow(color: s.shadow, radius: s.shadowRadius)
    }
}

/// 페이지 머리: 큰 제목 + 설명.
struct PageHeader: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).textRole(.pageTitle).tracking(-0.3).fixedSize(horizontal: false, vertical: true)
            if let subtitle {
                Text(subtitle).textRole(.pageSubtitle).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 24)
    }
}

/// 옆줄 그릇 (처음 안내의 단계 목록).
struct SidebarSurface<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 4) { content; Spacer() }
            .padding(.horizontal, 14).padding(.vertical, 28)
            .frame(width: Surface.sidebarWidth)
            .frame(maxHeight: .infinity)
            .background(Surface.sidebar)
            .overlay(alignment: .trailing) { Rectangle().fill(Surface.sidebarLine).frame(width: 1) }
    }
}

/// 옆줄의 단계 한 줄.
struct SidebarStep: View {
    let number: Int
    let title: String
    let on: Bool
    let done: Bool
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(on ? Theme.accentC : .clear)
                Circle().stroke(on || done ? Theme.accentC : Theme.pendingDot, lineWidth: 1.5)
                if done {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(Theme.accentC)
                } else {
                    Text("\(number)").font(.system(size: 12, weight: .semibold)).foregroundStyle(on ? .white : Theme.ink2C)
                }
            }
            .frame(width: 22, height: 22)
            Text(title).textRole(on ? .sidebarItemOn : .sidebarItem)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(on ? Surface.sidebarRowSelected : AnyShapeStyle(Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.black.opacity(on ? 0.08 : 0), lineWidth: 0.5)))
        .contentShape(Rectangle())
    }
}
