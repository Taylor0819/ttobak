import SwiftUI
import TtobakCore

/// 받아 온 모델 목록. 회사(와 키)마다 한 번 받아 두고 다시 씁니다.
@MainActor
final class ModelStore: ObservableObject {
    static let shared = ModelStore()
    @Published var lists: [Provider: [ModelInfo]] = [:]
    @Published var loading: Set<Provider> = []
    @Published var errors: [Provider: String] = [:]
    private var loadedKey: [Provider: String] = [:]

    func loadIfNeeded(_ p: Provider, apiKey: String) {
        let key = p == .openrouter ? "" : apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if p != .openrouter && key.isEmpty { lists[p] = nil; errors[p] = nil; loadedKey[p] = nil; return }
        guard !loading.contains(p), loadedKey[p] != key || lists[p] == nil else { return }
        loading.insert(p)
        errors[p] = nil
        loadedKey[p] = key
        Task {
            do {
                lists[p] = try await ModelCatalog.fetch(provider: p, apiKey: key, baseURL: AppSettings.baseOverride(for: p))
            } catch {
                lists[p] = nil
                errors[p] = "모델 목록을 받지 못했어요. 키를 확인하거나 아래에 id를 직접 넣어 주세요."
            }
            loading.remove(p)
        }
    }
}

/// 지금 고른 모델(이름·태그·id·가격)과 [바꾸기…] 버튼.
/// compact = 처음 안내 스테이지의 흰 칸 안 (아이콘 칸 없이 한 줄).
struct ModelPickerField: View {
    let provider: Provider
    @Binding var modelID: String          // 빈 문자열 = 기본 모델
    var apiKey = ""                       // 이 키로 쓸 수 있는 모델 목록을 받아 옵니다
    var compact = false
    @State private var showing = false
    @ObservedObject private var store = ModelStore.shared

    private var effectiveID: String { modelID.trimmingCharacters(in: .whitespaces).isEmpty ? provider.defaultModel : modelID }
    private var info: ModelInfo? {
        (ModelCatalog.recommended(for: provider) + (store.lists[provider] ?? [])).first { $0.id == effectiveID }
    }

    var body: some View {
        HStack(spacing: 12) {
            if !compact {
                Image(systemName: "sparkles").font(.system(size: 15)).foregroundStyle(Theme.accentC)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Surface.wash))
            }
            if compact {
                HStack(spacing: 8) {
                    Text(info?.name ?? effectiveID).font(.system(size: 14.5, weight: .bold)).foregroundStyle(Theme.inkC).lineLimit(1)
                    ModelTags(id: effectiveID, info: info, provider: provider)
                    Text(info.map(ModelPickerField.shortPrice) ?? "").font(.system(size: 12.5)).monospacedDigit().foregroundStyle(Theme.ink2C)
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(info?.name ?? effectiveID).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Theme.inkC).lineLimit(1)
                        ModelTags(id: effectiveID, info: info, provider: provider)
                    }
                    HStack(spacing: 4) {
                        Text(effectiveID).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Theme.ink3C)
                            .padding(.horizontal, 4)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Surface.hairline, lineWidth: 1))
                        Text("· " + (info?.priceText ?? "가격 정보 없음")).font(.system(size: 12)).monospacedDigit().foregroundStyle(Theme.ink2C)
                    }
                    .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button("바꾸기…") { showing = true }.buttonStyle(CapsuleSecondaryStyle(place: compact ? .inField : .light))
        }
        .onAppear { if provider == .openrouter { store.loadIfNeeded(provider, apiKey: apiKey) } }
        .popover(isPresented: $showing, arrowEdge: .bottom) {
            ModelPickerList(provider: provider, selection: $modelID, apiKey: apiKey) { showing = false }
        }
    }

    static func shortPrice(_ m: ModelInfo) -> String {
        if m.isFree { return "" }
        guard let i = m.inputPerMillion, let o = m.outputPerMillion else { return "" }
        return "\(ModelPickerList.money(i)) · \(ModelPickerList.money(o))"
    }
}

/// 추천 = 옅은 칩, 무료 = 꽉 찬 쪽빛, 기록·학습 가능 = 테두리.
struct ModelTags: View {
    let id: String
    let info: ModelInfo?
    let provider: Provider
    var body: some View {
        HStack(spacing: 4) {
            if id == provider.defaultModel { Tag(kind: .recommended) }
            if info?.isFree == true || id.hasSuffix(":free") { Tag(kind: .free); Tag(kind: .logs) }
        }
    }
}

struct ModelPickerList: View {
    let provider: Provider
    @Binding var selection: String
    var apiKey = ""
    var close: () -> Void
    var initialQuery = ""                       // 미리보기 그림용
    @ObservedObject private var store = ModelStore.shared
    @State private var query = ""
    @State private var freeOnly = false
    @State private var custom = ""

    private var recommended: [ModelInfo] {
        provider == .openrouter ? ModelCatalog.openRouterRecommended(from: fetched) : ModelCatalog.recommended(for: provider)
    }
    private var fetched: [ModelInfo] { store.lists[provider] ?? [] }
    private var all: [ModelInfo] { ModelCatalog.filter(fetched, query: query, freeOnly: freeOnly) }
    private var isLoading: Bool { store.loading.contains(provider) }
    private var shownRecommended: [ModelInfo] { ModelCatalog.filter(recommended, query: query, freeOnly: freeOnly) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.ink2C)
                        TextField("", text: $query, prompt: Text("검색 (예: gemma, gpt, claude)").foregroundStyle(Theme.ink3C))
                            .textFieldStyle(.plain).font(.system(size: 13.5)).foregroundStyle(Theme.inkC)
                        if !fetched.isEmpty {
                            Text("\(all.count) / \(fetched.count)").font(.system(size: 12)).monospacedDigit().foregroundStyle(Theme.ink3C)
                        }
                    }
                    .padding(.horizontal, 11).frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 11).fill(.white))
                    .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.accentC, lineWidth: 1))
                    .overlay(RoundedRectangle(cornerRadius: 11).inset(by: -3.5).stroke(Surface.tint, lineWidth: 3.5))
                    if provider == .openrouter {
                        Toggle("무료만", isOn: $freeOnly).toggleStyle(.switch).controlSize(.mini).font(.system(size: 13))
                    }
                }
                .padding(.horizontal, 2).padding(.bottom, 10)
            List {
                Section { ForEach(shownRecommended) { row($0) } } header: { sectionHeader("추천", count: nil, spinning: false) }
                Section {
                    if let e = store.errors[provider] { StatusLine(kind: .bad, text: e) }
                    if provider != .openrouter && apiKey.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("API 키를 넣으면 그 키로 쓸 수 있는 모델이 모두 나와요.")
                            .font(.system(size: 12)).foregroundStyle(Theme.ink2C).listRowSeparator(.hidden)
                    }
                    ForEach(all) { row($0) }
                } header: {
                    sectionHeader(!query.isEmpty ? "검색 결과" : provider == .openrouter ? "전체" : "내 키로 쓸 수 있는 모델",
                                  count: isLoading || fetched.isEmpty ? nil : all.count, spinning: isLoading)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 2).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 14).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Surface.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            HStack(spacing: 8) {
                TextField("", text: $custom, prompt: Text("모델 id 직접 입력").foregroundStyle(Theme.ink3C))
                    .textFieldStyle(.plain).font(.system(size: 12.5, design: .monospaced)).foregroundStyle(Theme.inkC)
                    .padding(.horizontal, 11).frame(height: 30)
                    .whitePlate(radius: 10, stroke: true)
                Button("쓰기") { pick(custom) }.buttonStyle(CapsuleSecondaryStyle())
                    .disabled(custom.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.top, 10)
            Text(provider != .openrouter
                 ? "가격은 추천 모델만 표시해요. 나머지는 \(provider.displayName) 가격표를 확인해 주세요."
                 : "가격은 OpenRouter 공개 목록 기준. 무료 모델은 요청 한도가 있고, 보낸 글을 제공사가 기록하거나 학습에 쓸 수 있어요.")
                .font(.system(size: 12)).foregroundStyle(Theme.ink2C).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 7).padding(.horizontal, 2)
        }
        .padding(12)
        .environment(\.colorScheme, .light)
        .tint(Theme.accentC)
        .frame(width: 420, height: 470)
        .onAppear {
            if query.isEmpty { query = initialQuery }
            store.loadIfNeeded(provider, apiKey: apiKey)
        }
    }

    private func sectionHeader(_ t: String, count: Int?, spinning: Bool) -> some View {
        HStack(spacing: 6) {
            Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.ink2C)
            if let count { Text("· \(count)개").font(.system(size: 12)).foregroundStyle(Theme.ink3C) }
            if spinning { ProgressView().controlSize(.mini) }
        }
    }

    static func money(_ v: Double) -> String {
        if v >= 10 { return String(format: "$%.0f", v) }
        var s = String(format: "$%.3f", v)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    private func row(_ m: ModelInfo) -> some View {
        let current = (selection.isEmpty ? provider.defaultModel : selection) == m.id
        return Button { pick(m.id) } label: {
            HStack(spacing: 8) {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                    .foregroundStyle(current ? Theme.accentC : .clear).frame(width: 14)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(m.name).font(.system(size: 13.5, weight: current ? .semibold : .medium))
                            .foregroundStyle(current ? Theme.accentC : Theme.inkC).lineLimit(1)
                        ModelTags(id: m.id, info: m, provider: provider)
                    }
                    HStack(spacing: 0) {
                        Text(m.id).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.ink3C)
                        if let note = m.note { Text(" · \(note)").font(.system(size: 12)).foregroundStyle(Theme.ink2C) }
                    }
                    .lineLimit(1)
                }
                Spacer(minLength: 6)
                if !m.isFree, let i = m.inputPerMillion, let o = m.outputPerMillion {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(Self.money(i)) · \(Self.money(o))").font(.system(size: 12.5)).monospacedDigit().foregroundStyle(Theme.inkC)
                        Text("입력 · 출력 /100만").font(.system(size: 11)).foregroundStyle(Theme.ink3C)
                    }
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10).fill(current ? Surface.tint : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
        .listRowSeparatorTint(Surface.hairline)
        .listRowBackground(Color.clear)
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
        case .anthropic:
            return "Anthropic 공개 문서: 허락 없이는 API로 보낸 글을 모델 학습에 쓰지 않아요. 보관 기간은 Anthropic 정책을 확인해 주세요."
        case .google:
            return "Google 약관: 무료 구간으로 보낸 글은 제품 개선에 쓰이고 사람이 읽을 수 있어요. 결제를 켠 계정은 개선에 쓰지 않아요."
        case .xai:
            return "Grok(xAI)의 학습·보관 정책은 확인하지 못했어요. 쓰기 전에 xAI 약관을 직접 확인해 주세요."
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
