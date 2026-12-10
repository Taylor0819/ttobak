import AppKit
import TtobakCore

/// 단축키 한 번 → 맞춤법 교정본, 한 번 더 → AI 정제본(번갈아). Tab 적용, Esc 닫기.
/// AI 정제 쪽에서는 ← →나 칩으로 말투를 바꿉니다. 바꾼 말투는 이 패널에만 쓰입니다.
final class Coordinator {
    /// 처음 안내 5단계(써 보기)가 듣는 알림. userInfo["event"] = "correct" | "refine" | "apply".
    /// 또박 자신의 창(써 보기 칸)에서 일어난 일만 보냅니다.
    static let tryProgress = Notification.Name("Coordinator.tryProgress")
    private let panel = Panel()
    private let client = LLMClient(appTitle: Brand.asciiName)
    private var session: FieldSession?
    private var results = ResultCache()
    private var mode: Mode = .correct          // 마지막으로 결과를 보여 준 쪽
    private var side: Mode = .correct          // 지금 패널에 보이는 쪽 (불러오는 중·오류 포함)
    private var tone: Tone = .basic
    private var customTone = ""
    private var loading: Mode?
    /// 말투를 바꾸면 앞 요청의 답은 버립니다.
    private var generation = 0
    private var pendingTone: DispatchWorkItem?
    private var task: Task<Void, Never>?
    private var monitors: [Any] = []
    private var autoHide: DispatchWorkItem?
    private var lastStreamDraw = Date.distantPast

    var onNeedsPermission: (() -> Void)?
    var onHotKey: (() -> Void)?
    var isPanelVisible: Bool { panel.isVisible }

    init() {
        panel.onPickTone = { [weak self] t in self?.chooseTone(t, byKey: false) }
        panel.onMakeDefault = { [weak self] in self?.makeToneDefault() }
        // 다른 앱으로 바꾸거나, 패널 밖을 클릭하거나, 계속 타이핑하면 닫습니다.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] note in
            guard let self, self.panel.isVisible else { return }
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.processIdentifier != self.session?.pid { self.dismiss() }
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            guard let self, self.panel.isVisible, !self.panel.frame.contains(NSEvent.mouseLocation) else { return }
            self.dismiss()
        }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] _ in
            // 등록한 단축키(Tab·Esc·트리거)는 여기 오지 않습니다. 그 밖의 키를 치면 글이 바뀌니 닫습니다.
            guard let self, self.panel.isVisible else { return }
            self.dismiss()
        }) { monitors.append(m) }
    }

    private var hotKeyText: String { AppSettings.shared.hotKey.display }

    // MARK: 단축키

    func hotKeyPressed() {
        onHotKey?()
        TonePrompts.shared.reload()      // 고친 말투 파일이 바로 반영되게
        if panel.isVisible, let s = session, AXField.isStillFocused(s) {
            if loading != nil { return }          // 요청 중에는 무시
            switchMode()
        } else {
            start()
        }
    }

    private func start() {
        cancelRequest()
        results = ResultCache()
        mode = .correct
        side = .correct
        customTone = AppSettings.shared.customTone
        tone = AppSettings.shared.tone
        do {
            let s = try AXField.capture()
            session = s
            panel.setAnchor(field: s.fieldFrame, caret: s.caretFrame)
            log("capture app=\(s.bundleID) selection=\(s.usedSelection) chars=\(s.source.count)")
            request(.correct)
        } catch let e as CaptureError {
            session = nil
            if e == .notTrusted { onNeedsPermission?() }
            panel.setAnchor(field: nil, caret: nil)
            showTransient(e.message, isError: e != .empty && e != .terminal)
            log("capture failed: \(e)")
        } catch {
            session = nil
        }
    }

    private func switchMode() {
        let next = mode.other
        if results[next, tone] != nil {
            mode = next
            render()
        } else {
            request(next)
        }
    }

    private func request(_ m: Mode) {
        guard let s = session else { return }
        cancelRequest()
        showLoading(m)
        let id = generation
        let tone = self.tone
        let style = Style(tone, custom: customTone, pack: TonePrompts.shared.current.pack)
        let config = AppSettings.shared.config()
        let source = s.source
        task = Task { [weak self] in
            do {
                let raw = try await self?.client.complete(mode: m, text: source, config: config, style: style, onPartial: { partial in
                    DispatchQueue.main.async { self?.stream(partial, mode: m, id: id) }
                }) ?? ""
                let cleaned = try Prompts.clean(source: source, output: raw, mode: m)
                await MainActor.run {
                    guard let self, self.session === s, self.generation == id else { return }
                    self.results[m, tone] = cleaned
                    self.mode = m
                    self.loading = nil
                    self.render()
                }
            } catch is CancellationError {
                return
            } catch {
                let msg: String
                if let e = error as? Prompts.CleanError {
                    msg = e == .lineBreaksChanged ? "모델이 줄바꿈을 바꿔서 결과를 쓰지 않았어요. 다시 눌러 주세요." : "모델이 빈 답을 보냈어요."
                } else {
                    msg = error.localizedDescription
                }
                await MainActor.run {
                    guard let self, self.session === s, self.generation == id else { return }
                    self.loading = nil
                    self.panel.showMessage(msg, isError: true, mode: m)
                    self.setKeys(apply: false)
                    self.log("request failed: \(msg)")
                }
            }
        }
    }

    /// 받는 중인 글을 보여 줍니다. Tab은 다 받은 뒤에만 켭니다 (중간에 넣으면 뒷부분이 사라지므로).
    private func stream(_ text: String, mode m: Mode, id: Int) {
        guard generation == id, loading == m, Date().timeIntervalSince(lastStreamDraw) > 0.08 else { return }
        lastStreamDraw = Date()
        panel.showStreaming(m, text: text, hotKey: hotKeyText)
    }

    private func render() {
        guard let s = session, let r = results[mode, tone] else { return }
        side = mode
        showTones()
        panel.showResult(mode, source: s.source, result: r, hotKey: hotKeyText, otherReady: results[mode.other, tone] != nil)
        setKeys(apply: r != s.source)
        if s.pid == getpid() { NotificationCenter.default.post(name: Self.tryProgress, object: nil, userInfo: ["event": mode.rawValue]) }
        log("show mode=\(mode.rawValue) tone=\(tone.rawValue) changed=\(r != s.source) chars=\(r.count)")   // 글 내용은 남기지 않음
    }

    private func showLoading(_ m: Mode) {
        loading = m
        side = m
        autoHide?.cancel()
        showTones()
        panel.showLoading(m, hotKey: hotKeyText)
        setKeys(apply: false)
    }

    // MARK: 말투

    /// 칩을 누르거나 ← →. 이 패널에서 이미 받은 말투는 바로 보여 주고, 아니면 한 번 더 요청합니다.
    /// 화살표로 여러 칸을 지나갈 때는 멈춘 말투만 요청하도록 잠깐 기다립니다.
    func chooseTone(_ t: Tone, byKey: Bool) {
        guard panel.isVisible, session != nil, side == .refine else { return }
        if t == tone && (loading == .refine || results[.refine, t] != nil) { return }
        cancelRequest()
        tone = t
        log("tone \(t.rawValue)")
        if results[.refine, t] != nil {
            mode = .refine
            render()
        } else if byKey {
            showLoading(.refine)
            let work = DispatchWorkItem { [weak self] in self?.request(.refine) }
            pendingTone = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
        } else {
            request(.refine)
        }
    }

    func stepTone(_ step: Int) { chooseTone(tone.moved(by: step, custom: customTone), byKey: true) }

    /// 패널의 ‘기본으로’.
    private func makeToneDefault() {
        AppSettings.shared.tone = tone
        NotificationCenter.default.post(name: SettingsModel.toneChanged, object: nil)
        showTones()
        panel.refresh()
    }

    /// 말투 줄과 ← → 키는 AI 정제 쪽에서만.
    private func showTones() {
        let prompts = TonePrompts.shared.current
        panel.toneBar = ToneBar(tones: Tone.available(custom: customTone), selected: tone, isDefault: tone == AppSettings.shared.tone,
                                note: prompts.localProblem != nil ? "내 말투 파일 오류" : (prompts.origin == .local ? "내 말투 파일" : nil))
        setToneKeys(side == .refine)
    }

    private func setToneKeys(_ on: Bool) {
        let hk = HotKeyCenter.shared
        if on {
            hk.register(.previousTone, keyCode: 123, modifiers: 0) { [weak self] in self?.stepTone(-1) }   // ←
            hk.register(.nextTone, keyCode: 124, modifiers: 0) { [weak self] in self?.stepTone(1) }        // →
        } else {
            hk.unregister(.previousTone)
            hk.unregister(.nextTone)
        }
    }

    // MARK: Tab / Esc

    func applyShowing() {
        guard let s = session, side == mode, let r = results[mode, tone], r != s.source, loading == nil else { return }
        let applied = mode
        dismiss()
        switch AXField.apply(r, to: s) {
        case .success(let path):
            if s.pid == getpid() { NotificationCenter.default.post(name: Self.tryProgress, object: nil, userInfo: ["event": "apply"]) }
            log("applied mode=\(applied.rawValue) path=\(path.rawValue) app=\(s.bundleID)")
        case .failure(let f):
            session = s
            showTransient(f.message, isError: true)
            log("apply failed: \(f.message)")
        }
    }

    func dismiss() {
        cancelRequest()
        autoHide?.cancel()
        panel.hide()
        setKeys(apply: false, esc: false)
        setToneKeys(false)
        session = nil
        results = ResultCache()
    }

    private func cancelRequest() {
        generation += 1
        pendingTone?.cancel()
        pendingTone = nil
        task?.cancel()
        task = nil
        loading = nil
    }

    /// Tab·Esc는 패널이 떠 있을 때만 가로챕니다. 그 밖에는 평소처럼 앱으로 갑니다.
    private func setKeys(apply: Bool, esc: Bool = true) {
        let hk = HotKeyCenter.shared
        if apply {
            hk.register(.apply, keyCode: 48, modifiers: 0) { [weak self] in self?.applyShowing() }   // Tab
        } else {
            hk.unregister(.apply)
        }
        if esc {
            hk.register(.dismiss, keyCode: 53, modifiers: 0) { [weak self] in self?.dismiss() }      // Esc
        } else {
            hk.unregister(.dismiss)
        }
    }

    private func showTransient(_ text: String, isError: Bool) {
        setToneKeys(false)
        panel.showMessage(text, isError: isError)
        setKeys(apply: false)
        let work = DispatchWorkItem { [weak self] in self?.dismiss() }
        autoHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
    }

    // MARK: 디버그 (TTOBAK_DEBUG=1 일 때만 로그)

    func log(_ s: String) {
        guard ProcessInfo.processInfo.environment["TTOBAK_DEBUG"] == "1" else { return }
        FileHandle.standardError.write(Data("[ttobak] \(s)\n".utf8))
    }

    var debugState: String {
        "trusted=\(AXIsProcessTrusted()) visible=\(panel.isVisible) mode=\(mode.rawValue) loading=\(loading?.rawValue ?? "-") " +
        "tone=\(tone.rawValue) results=\(results.summary) arrows=\(HotKeyCenter.shared.isRegistered(.nextTone)) tab=\(HotKeyCenter.shared.isRegistered(.apply)) esc=\(HotKeyCenter.shared.isRegistered(.dismiss))"
    }
}
