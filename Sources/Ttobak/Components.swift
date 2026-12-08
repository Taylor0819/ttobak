import SwiftUI
import TtobakCore

// 시안 ② 쪽빛의 SwiftUI 부품. 색·글꼴은 Theme에서만 가져옵니다.

struct AccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: Theme.controlCornerRadius)
                .fill(Theme.accentC.opacity(configuration.isPressed ? 0.8 : 1)))
            .shadow(color: .black.opacity(0.12), radius: 0.5, y: 1)
    }
}

struct PlainButtonStyle2: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .foregroundStyle(Theme.inkC)
            .padding(.horizontal, 14).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: Theme.controlCornerRadius)
                .fill(configuration.isPressed ? Color(white: 0.94) : .white))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlCornerRadius).stroke(.black.opacity(0.25), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.08), radius: 0.5, y: 1)
    }
}

/// 키 모양 (SF Mono). primary = 쪽빛 채움.
struct KeyCap: View {
    let text: String
    var primary = false
    var large = false
    var pressed = false
    var body: some View {
        Text(text)
            .font(large ? .system(size: 15, weight: .medium, design: .monospaced) : Theme.keyFontC)
            .foregroundStyle(primary || pressed ? .white : Theme.inkC)
            .padding(.horizontal, large ? 8 : 5).frame(minWidth: large ? 30 : 0).frame(height: large ? 28 : 17)
            .background(RoundedRectangle(cornerRadius: large ? 6 : 4).fill(primary || pressed ? Theme.accentC : .white))
            .scaleEffect(pressed ? 0.92 : 1)
            .overlay(RoundedRectangle(cornerRadius: large ? 6 : 4).stroke(primary || pressed ? Theme.accentC : Color(nsColor: Theme.keyBorder), lineWidth: 1))
            .overlay(alignment: .bottom) {
                if !primary && !pressed { Rectangle().fill(Color(nsColor: Theme.keyBorder)).frame(height: 0.5).padding(.horizontal, 2) }
            }
    }
}

/// 회색 바탕 묶음.
struct GroupBox2<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 12)
            .whitePlate(radius: 14, stroke: true)
    }
}

struct GroupRow<Content: View>: View {
    var label: String = ""
    var divider = true
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                if !label.isEmpty {
                    Text(label).font(.system(size: 13)).foregroundStyle(Theme.inkC).frame(width: 72, alignment: .leading)
                }
                content.frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 9)
            if divider { Rectangle().fill(Theme.groupLine).frame(height: 1) }
        }
    }
}

/// 흰 칸이 움직이는 작은 탭 (OpenAI API 키 | OpenRouter).
struct SegmentTabs<T: Hashable>: View {
    @Binding var selection: T
    let items: [(T, String)]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { item in
                let on = item.0 == selection
                Text(item.1)
                    .font(.system(size: 12.5, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? Theme.inkC : Theme.ink2C)
                    .padding(.horizontal, 16).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(on ? Color.white : .clear)
                        .shadow(color: .black.opacity(on ? 0.12 : 0), radius: 1, y: 1))
                    .contentShape(Rectangle())
                    .onTapGesture { selection = item.0 }
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7).fill(Theme.segmentBackgroundC))
    }
}

/// 입력칸 모양 (흰 바탕, 얇은 테두리, 포커스 때 쪽빛 테).
struct FieldBox<Content: View>: View {
    var focused = false
    @ViewBuilder var content: Content
    var body: some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: Theme.controlCornerRadius).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlCornerRadius)
                .stroke(focused ? Theme.accentC : .black.opacity(0.22), lineWidth: focused ? 1 : 0.5))
    }
}

/// 상태 한 줄: 됐음 = 쪽빛 체크, 아직 = 회색 점, 문제 = 회색 원 안의 !
struct StatusLine: View {
    enum Kind { case ok, pending, bad }
    let kind: Kind
    let text: String
    var action: (label: String, run: () -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            switch kind {
            case .ok:
                Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(Theme.accentC)
            case .pending:
                Circle().fill(Theme.pendingDot).frame(width: 8, height: 8)
            case .bad:
                Image(systemName: "exclamationmark.circle").font(.system(size: 13)).foregroundStyle(Theme.errorIconC)
            }
            Text(text)
                .font(.system(size: kind == .ok ? 12.5 : 12, weight: kind == .ok ? .semibold : .regular))
                .foregroundStyle(kind == .ok ? Theme.accentC : (kind == .bad ? Theme.inkC : Theme.ink2C))
                .fixedSize(horizontal: false, vertical: true)
            if let action {
                Button(action.label, action: action.run).buttonStyle(.plain)
                    .font(.system(size: 12)).foregroundStyle(Theme.accentC)
            }
        }
    }
}

/// 안내 상자: 쪽빛 방패 + 굵은 첫 줄 + 옅은 쪽빛을 깐 흰 바탕.
struct NoticeBox: View {
    let headline: String
    var detail: String? = nil
    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.shield.fill").foregroundStyle(Theme.accentC).font(.system(size: 14)).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(headline).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.inkC).lineSpacing(2)
                if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(Theme.ink2C).lineSpacing(2) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 13).padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Surface.wash))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Surface.hairline, lineWidth: 1))
    }
}

/// 민감한 글 안내 (전체: 상자 / 짧게: 상자 없이 한 줄).
struct DataNoticeBox: View {
    let provider: Provider
    var showPolicy = true
    var body: some View {
        if showPolicy {
            NoticeBox(headline: DataNotice.sendLine(provider), detail: DataNotice.policyLine(provider))
        } else {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.shield.fill").font(.system(size: 12)).foregroundStyle(Theme.accentC)
                Text(DataNotice.sendLine(provider)).font(.system(size: 12)).foregroundStyle(Theme.inkC)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// 무료 모델 표시 (목록에서 유일한 색 칩).
struct FreeTag: View {
    var body: some View {
        Text(DataNotice.freeTag).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Theme.accentC)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 4).fill(Theme.accentTintC))
    }
}

/// 지금 단축키(키 모양) + [단축키 바꾸기]. 녹화 중에는 쪽빛 테, 겹치는 조합이면 안내 상자.
struct HotKeyControl: View {
    @ObservedObject var model: SettingsModel
    var large = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if model.recording {
                    Text("새 단축키를 누르세요… (Esc 취소)")
                        .font(.system(size: 12)).foregroundStyle(Theme.accentC)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: Theme.controlCornerRadius).fill(.white))
                        .overlay(RoundedRectangle(cornerRadius: Theme.controlCornerRadius).stroke(Theme.accentC, lineWidth: 1))
                        .shadow(color: Theme.accentTintC, radius: 3)
                    Button("취소") { model.stopRecording(nil) }.buttonStyle(PlainButtonStyle2())
                } else {
                    HStack(spacing: 4) {
                        ForEach(Array(model.hotKey.parts.enumerated()), id: \.offset) { KeyCap(text: $0.element, large: large) }
                    }
                    Button("단축키 바꾸기") { model.startRecording() }.buttonStyle(PlainButtonStyle2())
                }
            }
            if let p = model.pendingClash {
                VStack(alignment: .leading, spacing: 8) {
                    NoticeBox(headline: "\(p.spec.display)는 macOS에서 ‘\(p.name)’에 쓰는 단축키예요.",
                              detail: "그래도 쓰면 그 기능 대신 또박이 열려요.")
                    HStack(spacing: 8) {
                        Button("다시 고르기") { model.startRecording() }.buttonStyle(AccentButtonStyle())
                        Button("그래도 쓰기") { model.acceptClash() }.buttonStyle(PlainButtonStyle2())
                    }
                }
            } else if !model.hotKeyNote.isEmpty {
                Text(model.hotKeyNote).font(Theme.capFontC).foregroundStyle(Theme.ink2C)
            }
        }
    }
}
