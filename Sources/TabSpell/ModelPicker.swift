import SwiftUI
import TabSpellCore

/// OpenRouter 공개 모델 목록. 한 번 받아 두고 다시 씁니다.
@MainActor
final class OpenRouterCatalog: ObservableObject {
    static let shared = OpenRouterCatalog()
    @Published var models: [ModelInfo] = []
    @Published var loading = false
    @Published var error: String?

    func loadIfNeeded() {
        guard models.isEmpty, !loading else { return }
        loading = true
        error = nil
        Task {
            do { models = try await ModelCatalog.fetchOpenRouter() }
            catch { self.error = "모델 목록을 받지 못했어요. 아래에 id를 직접 넣을 수 있어요." }
            loading = false
        }
    }
}

/// 지금 고른 모델(이름·id·가격)과 [바꾸기…] 버튼.
struct ModelPickerField: View {
    let provider: Provider
    @Binding var modelID: String          // 빈 문자열 = 기본 모델
    @State private var showing = false
    @ObservedObject private var catalog = OpenRouterCatalog.shared

    private var effectiveID: String { modelID.trimmingCharacters(in: .whitespaces).isEmpty ? provider.defaultModel : modelID }
    private var info: ModelInfo? {
        let pool = provider == .openai ? ModelCatalog.openAIRecommended : catalog.models
        return pool.first { $0.id == effectiveID }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(info?.name ?? effectiveID).font(.system(size: 13)).foregroundStyle(Theme.inkC)
                Text(info.map { "\($0.id) · \($0.priceText)" } ?? effectiveID)
                    .font(.system(size: 11.5)).foregroundStyle(Theme.ink2C).lineLimit(1)
            }
            Spacer()
            Button("바꾸기…") { showing = true }.buttonStyle(PlainButtonStyle2())
        }
        .onAppear { if provider == .openrouter { catalog.loadIfNeeded() } }
        .popover(isPresented: $showing, arrowEdge: .bottom) {
            ModelPickerList(provider: provider, selection: $modelID) { showing = false }
        }
    }
}

struct ModelPickerList: View {
    let provider: Provider
    @Binding var selection: String
    var close: () -> Void
    @ObservedObject private var catalog = OpenRouterCatalog.shared
    @State private var query = ""
    @State private var freeOnly = false
    @State private var custom = ""

    private var recommended: [ModelInfo] {
        provider == .openai ? ModelCatalog.openAIRecommended : ModelCatalog.openRouterRecommended(from: catalog.models)
    }
    private var all: [ModelInfo] {
        provider == .openai ? [] : ModelCatalog.filter(catalog.models, query: query, freeOnly: freeOnly)
    }
    private var shownRecommended: [ModelInfo] { ModelCatalog.filter(recommended, query: query, freeOnly: freeOnly) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if provider == .openrouter {
                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.ink2C)
                        TextField("검색 (예: gemma, gpt, claude)", text: $query).textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 6).fill(.white))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.black.opacity(0.22), lineWidth: 0.5))
                    Toggle("무료만", isOn: $freeOnly).toggleStyle(.checkbox).tint(Theme.accentC)
                }
            }
            List {
                Section { ForEach(shownRecommended) { row($0) } } header: { sectionHeader("추천", spinning: false) }
                if provider == .openrouter {
                    Section {
                        if let e = catalog.error { StatusLine(kind: .bad, text: e) }
                        ForEach(all) { row($0) }
                    } header: {
                        sectionHeader(catalog.loading ? "전체 (불러오는 중…)" : "전체 \(all.count)개", spinning: catalog.loading)
                    }
                }
            }
            .listStyle(.inset)
            HStack {
                TextField("모델 id 직접 입력", text: $custom).textFieldStyle(.roundedBorder)
                Button("쓰기") { pick(custom) }.buttonStyle(PlainButtonStyle2()).disabled(custom.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text(provider == .openai
                 ? "OpenAI의 다른 모델은 id를 직접 넣으세요 (developers.openai.com의 모델 목록 참고)."
                 : "가격은 OpenRouter 공개 목록 기준. 무료 모델은 요청 한도가 있고, 보낸 글을 제공사가 기록하거나 학습에 쓸 수 있어요.")
                .font(.system(size: 12)).foregroundStyle(Theme.ink2C).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .environment(\.colorScheme, .light)
        .frame(width: 440, height: provider == .openai ? 330 : 480)
        .onAppear { if provider == .openrouter { catalog.loadIfNeeded() } }
    }

    private func sectionHeader(_ t: String, spinning: Bool) -> some View {
        HStack(spacing: 6) {
            Text(t).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.ink2C)
            if spinning { ProgressView().controlSize(.mini) }
        }
    }

    private func row(_ m: ModelInfo) -> some View {
        let current = (selection.isEmpty ? provider.defaultModel : selection) == m.id
        return Button { pick(m.id) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(m.name).font(.system(size: 13, weight: current ? .semibold : .regular)).foregroundStyle(Theme.inkC)
                        if let note = m.note { Text(note).font(.caption2).foregroundStyle(.secondary) }
                        if m.isFree { FreeTag() }
                    }
                    Text("\(m.id) · \(m.priceText)").font(.system(size: 11.5)).foregroundStyle(Theme.ink2C).lineLimit(1)
                }
                Spacer()
                if current { Image(systemName: "checkmark").foregroundStyle(Theme.accentC) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pick(_ id: String) {
        let t = id.trimmingCharacters(in: .whitespaces)
        if t.hasSuffix(":free"), !UserDefaults.standard.bool(forKey: "freeNoticeShown") {
            UserDefaults.standard.set(true, forKey: "freeNoticeShown")
            let alert = NSAlert()
            alert.messageText = "무료 모델 안내"
            alert.informativeText = DataNotice.freeFirstTime
            alert.addButton(withTitle: "알겠어요")
            alert.runModal()
        }
        selection = t == provider.defaultModel ? "" : t   // 기본값은 빈 값으로 저장 (나중에 기본값이 바뀌면 따라감)
        close()
    }
}

/// 민감한 글 경고. 문구는 제공사의 공개 정책(2026-12 확인)에 있는 것만 씁니다.
/// OpenAI: developers.openai.com/api/docs/guides/your-data
/// OpenRouter: openrouter.ai/docs/features/privacy-and-logging
enum DataNotice {
    static func sendLine(_ p: Provider) -> String {
        "단축키를 누르면 그 글이 \(p.displayName)의 고른 모델로 전송돼요. 비밀번호, 개인정보, 회사 기밀은 그 제공사를 믿을 수 있을 때만 쓰세요."
    }
    static func policyLine(_ p: Provider) -> String {
        switch p {
        case .openai:
            return "OpenAI 공개 정책: API로 보낸 글은 기본적으로 모델 학습에 쓰이지 않고, 남용 감시를 위해 최대 30일 보관돼요."
        case .openrouter:
            return "OpenRouter는 모델 뒤의 제공사마다 기록·학습 정책이 달라요. 무료(:free) 모델은 보낸 글을 기록하거나 학습에 쓸 수 있어요. openrouter.ai/settings/privacy에서 학습하는 제공사를 막을 수 있어요(유료·무료 설정이 따로 있어요)."
        }
    }
    static let freeTag = "기록·학습 가능"
    static let freeFirstTime = "무료(:free) 모델은 보낸 글을 제공사가 기록하거나 학습에 쓸 수 있어요. 비밀번호, 개인정보, 회사 기밀이 담긴 글에는 쓰지 마세요."
}

/// 모델 옆에 붙는 한 줄 경고.
struct SensitiveNote: View {
    let provider: Provider
    var body: some View {
        DataNoticeBox(provider: provider, showPolicy: false)
    }
}
