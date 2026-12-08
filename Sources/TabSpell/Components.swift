import SwiftUI
import TabSpellCore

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
    var body: some View {
        Text(text)
            .font(Theme.keyFontC)
            .foregroundStyle(primary ? .white : Theme.inkC)
            .padding(.horizontal, 5).frame(height: 17)
            .background(RoundedRectangle(cornerRadius: 4).fill(primary ? Theme.accentC : .white))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(primary ? Theme.accentC : Color(nsColor: Theme.keyBorder), lineWidth: 1))
    }
}

/// 회색 바탕 묶음.
struct GroupBox2<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: Theme.groupCornerRadius).fill(Theme.groupBackground))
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
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            switch kind {
            case .ok:
                Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Theme.accentC)
            case .pending:
                Circle().fill(Theme.ink3C).frame(width: 8, height: 8)
            case .bad:
                Text("!").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.ink2C)
                    .frame(width: 15, height: 15)
                    .overlay(Circle().stroke(Theme.ink2C, lineWidth: 1.3))
            }
            Text(text)
                .font(.system(size: 12.5, weight: kind == .ok ? .semibold : .regular))
                .foregroundStyle(kind == .ok ? Theme.accentC : (kind == .bad ? Theme.inkC : Theme.ink2C))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 민감한 글 안내 (회색 묶음, 쪽빛 방패).
struct DataNoticeBox: View {
    let provider: Provider
    var showPolicy = true
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.shield").foregroundStyle(Theme.accentC).font(.system(size: 13))
            VStack(alignment: .leading, spacing: 4) {
                Text(DataNotice.sendLine(provider)).font(.system(size: 12)).foregroundStyle(Theme.inkC)
                if showPolicy {
                    Text(DataNotice.policyLine(provider)).font(.system(size: 11.5)).foregroundStyle(Theme.ink2C)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.groupBackground))
    }
}

/// 단축키 녹화 칸.
struct HotKeyField: View {
    @ObservedObject var model: SettingsModel
    var body: some View {
        Button { model.recording ? model.stopRecording(nil) : model.startRecording() } label: {
            Text(model.recording ? "새 단축키를 누르세요 · Esc 취소" : model.hotKey.display)
                .font(model.recording ? .system(size: 12) : Theme.keyFontC)
                .foregroundStyle(model.recording ? Theme.accentC : Theme.inkC)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: Theme.controlCornerRadius).fill(.white))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlCornerRadius)
                    .stroke(model.recording ? Theme.accentC : .black.opacity(0.22), lineWidth: model.recording ? 1 : 0.5))
        }
        .buttonStyle(.plain)
    }
}
