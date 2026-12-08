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
                Text(info?.name ?? effectiveID)
                Text(info.map { "\($0.id) · \($0.priceText)" } ?? effectiveID)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button("바꾸기…") { showing = true }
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
                    TextField("검색 (예: gemma, gpt, claude)", text: $query).textFieldStyle(.roundedBorder)
                    Toggle("무료만", isOn: $freeOnly).toggleStyle(.checkbox)
                }
            }
            List {
                Section("추천") {
                    ForEach(shownRecommended) { row($0) }
                }
                if provider == .openrouter {
                    Section(catalog.loading ? "전체 (불러오는 중…)" : "전체 \(all.count)개") {
                        if let e = catalog.error { Text(e).font(.caption).foregroundStyle(.red) }
                        ForEach(all) { row($0) }
                    }
                }
            }
            .listStyle(.inset)
            HStack {
                TextField("모델 id 직접 입력", text: $custom).textFieldStyle(.roundedBorder)
                Button("쓰기") { pick(custom) }.disabled(custom.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text(provider == .openai
                 ? "OpenAI의 다른 모델은 id를 직접 넣으세요 (developers.openai.com의 모델 목록 참고)."
                 : "가격은 OpenRouter 공개 목록 기준. 무료 모델은 요청 한도가 있고 제공사가 글을 기록할 수 있어요.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(width: 440, height: provider == .openai ? 330 : 480)
        .onAppear { if provider == .openrouter { catalog.loadIfNeeded() } }
    }

    private func row(_ m: ModelInfo) -> some View {
        let current = (selection.isEmpty ? provider.defaultModel : selection) == m.id
        return Button { pick(m.id) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(m.name)
                        if let note = m.note { Text(note).font(.caption2).foregroundStyle(.secondary) }
                    }
                    Text("\(m.id) · \(m.priceText)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if current { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pick(_ id: String) {
        let t = id.trimmingCharacters(in: .whitespaces)
        selection = t == provider.defaultModel ? "" : t   // 기본값은 빈 값으로 저장 (나중에 기본값이 바뀌면 따라감)
        close()
    }
}
