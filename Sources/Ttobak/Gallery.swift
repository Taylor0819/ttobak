import AppKit
import ImageIO
import SwiftUI
import TtobakCore

/// 화면 미리보기: TTOBAK_GALLERY=<폴더>로 실행하면 모든 화면을 화면 밖에 그려 PNG로 저장하고 끝납니다.
/// 단축키·메뉴바·키체인·손쉬운 사용은 건드리지 않습니다 (디자인 확인 전용).
@MainActor
enum Gallery {
    static func run(into dir: String) {
        Surface.paintedGlassOnly = true      // 화면 밖 그림에는 화면 합성 유리가 안 그려지므로 칠한 유리로
        let out = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        // 패널 상태들
        let panel = Panel()
        panel.offscreen = true
        let src = "안녕 하세요. 오늘 날씨가 좋내요. 회의는 3시 에 시작 할께요."
        let fixed = "안녕하세요. 오늘 날씨가 좋네요. 회의는 3시에 시작할게요."
        let refined = "안녕하세요. 오늘은 날씨가 참 좋네요. 회의는 3시에 시작하겠습니다."
        let hk = HotKeySpec.default.display
        func bar(_ selected: Tone, isDefault: Bool = true, custom: String = "") -> ToneBar {
            ToneBar(tones: Tone.available(custom: custom), selected: selected, isDefault: isDefault)
        }
        let panels: [(String, () -> Void)] = [
            ("panel-1-loading", { panel.showLoading(.correct, hotKey: hk) }),
            ("panel-2-correct", { panel.showResult(.correct, source: src, result: fixed, hotKey: hk, otherReady: false) }),
            ("panel-3-refine", { panel.toneBar = bar(.basic); panel.showResult(.refine, source: src, result: refined, hotKey: hk, otherReady: true) }),
            ("tone-1-work", { panel.toneBar = bar(.work, isDefault: false)
                              panel.showResult(.refine, source: src, result: "안녕하세요. 오늘은 날씨가 참 좋네요. 회의는 3시에 시작할 예정이니 참고 부탁드립니다.", hotKey: hk, otherReady: true) }),
            ("tone-0-flirt", { panel.toneBar = bar(.flirt, isDefault: false)
                               let e = TonePack.builtIn.examples(.flirt)[0]
                               panel.showResult(.refine, source: e.before, result: e.after, hotKey: hk, otherReady: true) }),
            ("tone-2-loading", { panel.toneBar = bar(.short, isDefault: false); panel.showLoading(.refine, hotKey: hk) }),
            ("tone-3-mine", { panel.toneBar = bar(.mine, custom: "담백하게")
                              panel.showResult(.refine, source: src, result: "안녕하세요. 날씨 좋네요. 회의는 3시에 시작해요.", hotKey: hk, otherReady: true) }),
            ("tone-4-error", { panel.toneBar = bar(.flirt, isDefault: false)
                               panel.showMessage("OpenAI 키가 올바르지 않습니다. 설정을 확인해 주세요.", isError: true, mode: .refine) }),
            ("panel-4-clean", { panel.showResult(.correct, source: fixed, result: fixed, hotKey: hk, otherReady: false) }),
            ("panel-5-error", { panel.showMessage("OpenAI 키가 올바르지 않습니다. 설정을 확인해 주세요.", isError: true, mode: .correct) }),
            ("panel-6-notice", { panel.showMessage("입력창을 찾지 못했어요. 글을 쓰는 칸을 클릭한 뒤 다시 눌러 주세요.", isError: false) }),
        ]
        for (name, show) in panels {
            show()
            save(view: panel.window.contentView!, to: out.appendingPathComponent("\(name).png"), shadowed: true)
        }
        let long = [
            "안녕 하세요, 이번 주 회의 내용 정리해서 공유 드려요.",
            "먼저 일정은 원래 계획대로 진행 하기로 했습니다.",
            "디자인 시안은 목요일 까지 두 가지 안으로 준비할께요.",
            "지난번에 말씀하신 오류는 거의 다 고쳤는대, 한 가지가 아직 남아 있어요.",
            "원인을 찾는대 시간이 조금 걸릴것 같습니다.",
            "테스트는 다음주 월요일부터 시작하면 되요.",
            "필요한 자료가 있으면 언재든 편하게 말씀해 주세요.",
            "혹시 일정이 바뀌면 바로 알려 드리겠 습니다.",
            "그리고 회의실 예약은 제가 미리 해놓을께요.",
            "점심은 각자 먹고 한시에 다시 모이는 걸로 해요.",
            "마지막으로 이번 달 목표를 한번더 확인 부탁드립니다.",
            "읽어 주셔서 감사 합니다. 좋은 하루 보내세요!",
        ].joined(separator: "\n")
        var longFixed = long
        for (wrong, right) in [("안녕 하세요", "안녕하세요"), ("공유 드려요", "공유드려요"), ("진행 하기로", "진행하기로"),
                               ("목요일 까지", "목요일까지"), ("준비할께요", "준비할게요"), ("고쳤는대", "고쳤는데"), ("찾는대", "찾는 데"),
                               ("걸릴것", "걸릴 것"), ("다음주", "다음 주"), ("되요", "돼요"), ("언재든", "언제든"), ("드리겠 습니다", "드리겠습니다"),
                               ("해놓을께요", "해 놓을게요"), ("한시에", "한 시에"), ("한번더", "한 번 더"), ("감사 합니다", "감사합니다")] {
            longFixed = longFixed.replacingOccurrences(of: wrong, with: right)
        }
        panel.showStreaming(.correct, text: String(longFixed.prefix(420)), hotKey: "⌃⌥K")
        save(view: panel.window.contentView!, to: out.appendingPathComponent("long-1-streaming.png"), shadowed: true)
        panel.showResult(.correct, source: long, result: longFixed, hotKey: "⌃⌥K", otherReady: false)
        save(view: panel.window.contentView!, to: out.appendingPathComponent("long-2-result.png"), shadowed: true)
        (panel.window.contentView as? PanelCard)?.onToggleExpand()
        save(view: panel.window.contentView!, to: out.appendingPathComponent("long-3-expanded.png"), shadowed: true)
        panel.hide()
        panel.toneBar = bar(.work, isDefault: false)
        panel.showStreaming(.refine, text: String(longFixed.prefix(260)), hotKey: "⌃⌥K")
        save(view: panel.window.contentView!, to: out.appendingPathComponent("tone-5-streaming.png"), shadowed: true)
        panel.showResult(.refine, source: long, result: longFixed, hotKey: "⌃⌥K", otherReady: true)
        (panel.window.contentView as? PanelCard)?.onToggleExpand()
        save(view: panel.window.contentView!, to: out.appendingPathComponent("tone-6-expanded.png"), shadowed: true)
        panel.hide()

        // OpenRouter 목록을 받아 둔 뒤 그립니다 (공개 목록, 키 없음).
        ModelStore.shared.loadIfNeeded(.openrouter, apiKey: "")
        let deadline = Date().addingTimeInterval(10)
        while ModelStore.shared.loading.contains(.openrouter) && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }

        // 처음 안내: 각 장면마다 모델 상태를 따로 둡니다.
        func m(_ p: Provider, key: String, step: Int, check: SettingsModel.KeyCheck = .unchecked) -> SettingsModel {
            let x = SettingsModel(preview: p, key: key)
            x.onboardingStep = step
            x.check = check
            return x
        }
        func toned(_ x: SettingsModel, _ t: Tone, _ custom: String = "") -> SettingsModel {
            x.previewTone(t, custom: custom)
            return x
        }
        func tab(_ x: SettingsModel) -> SettingsModel {
            x.settingsTab = 1
            return x
        }
        let key = "sk-proj-previewpreviewpreview"   // 가짜 키 (점으로만 보임)
        func ob(_ x: SettingsModel, trusted: Bool, tried: Set<String> = [], frame: DemoFrame = DemoScript.still) -> AnyView {
            AnyView(OnboardingView(model: x, finish: { _ in }, demoFrame: frame, trustedOverride: trusted, triedOverride: tried))
        }
        func st(_ x: SettingsModel, ready: Bool = true, update: String? = nil, manual: Updates.Manual = .idle,
                prompts: TonePrompts = TonePrompts(preview: .init(pack: .builtIn, origin: .remote), fetched: Date())) -> AnyView {
            AnyView(SettingsView(model: x, trustedOverride: ready, updates: Updates(preview: update, manual: manual), prompts: prompts))
        }
        let recording = m(.openrouter, key: "sk-or-v1-previewpreviewpreview", step: 0, check: .ok)
        recording.models[.openrouter] = "google/gemma-4-31b-it:free"
        recording.recording = true
        recording.recordingParts = ["⌃", "⇧"]
        let refineFrame = DemoScript.frames().first { $0.panelKey == "r" && !$0.tabDown }!
        let win = Theme.onboardingSize
        let shots: [(String, AnyView, CGSize, String)] = [
            ("onboarding-1", ob(m(.openai, key: key, step: 0), trusted: false), win, "\(Brand.name) 시작하기"),
            ("onboarding-1-refine", ob(m(.openai, key: key, step: 0), trusted: false, frame: refineFrame), win, "\(Brand.name) 시작하기"),
            ("onboarding-2-off", ob(m(.openai, key: key, step: 1), trusted: false), win, "\(Brand.name) 시작하기"),
            ("onboarding-2-updated", AnyView(OnboardingView(model: m(.openai, key: key, step: 1), finish: { _ in }, demoFrame: DemoScript.still,
                                                           trustedOverride: false, triedOverride: [], staleOverride: true)), win, "\(Brand.name) 시작하기"),
            ("onboarding-2-removed", AnyView(OnboardingView(model: m(.openai, key: key, step: 1), finish: { _ in }, demoFrame: DemoScript.still,
                                                           trustedOverride: false, triedOverride: [], staleOverride: true, removalOverride: .done)), win, "\(Brand.name) 시작하기"),
            ("onboarding-2-on", ob(m(.openai, key: key, step: 1), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-3", ob(m(.openai, key: key, step: 2), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-3-ok", ob(m(.openai, key: key, step: 2, check: .ok), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-3b-openrouter", ob(m(.openrouter, key: "", step: 2), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-4", ob(m(.openai, key: key, step: 3), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-5-tone", ob(toned(m(.openai, key: key, step: 4), .work), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-5-tone-mine", ob(toned(m(.openai, key: key, step: 4), .mine, "담백하게, 끝은 ~요로"), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-6-ready", ob(m(.openai, key: key, step: 5, check: .ok), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-6-done", ob(m(.openai, key: key, step: 5, check: .ok), trusted: true, tried: ["correct", "refine", "apply"]), win, "\(Brand.name) 시작하기"),
            ("onboarding-6-notyet", ob(m(.openai, key: key, step: 5), trusted: false), win, "\(Brand.name) 시작하기"),
            ("settings-tone", st(tab(toned(m(.openai, key: key, step: 0, check: .ok), .work))), Theme.settingsSize, "\(Brand.name) 설정"),
            ("settings-tone-mine", st(tab(toned(m(.openai, key: key, step: 0, check: .ok), .mine, "담백하게, 끝은 ~요로"))), Theme.settingsSize, "\(Brand.name) 설정"),
            ("settings-openai", st(m(.openai, key: key, step: 0, check: .ok)), Theme.settingsSize, "\(Brand.name) 설정"),
            ("onboarding-3-anthropic", ob(m(.anthropic, key: "", step: 2), trusted: true), win, "\(Brand.name) 시작하기"),
            ("settings-google", st(m(.google, key: key, step: 0)), Theme.settingsSize, "\(Brand.name) 설정"),
            ("settings-update", st(m(.openai, key: key, step: 0, check: .ok), update: "1.2.0"), Theme.settingsSize, "\(Brand.name) 설정"),
            ("settings-latest", st(m(.openai, key: key, step: 0, check: .ok), manual: .latest), Theme.settingsSize, "\(Brand.name) 설정"),
            ("settings-tone-local", st(tab(toned(m(.openai, key: key, step: 0, check: .ok), .flirt)),
                                       prompts: TonePrompts(preview: .init(pack: .builtIn, origin: .local), fetched: nil)),
             Theme.settingsSize, "\(Brand.name) 설정"),
            ("settings-tone-broken", st(tab(toned(m(.openai, key: key, step: 0, check: .ok), .flirt)),
                                        prompts: TonePrompts(preview: .init(pack: .builtIn, origin: .builtIn, localProblem: "JSON 형식이 아니거나 schema가 없어요"), fetched: nil)),
             Theme.settingsSize, "\(Brand.name) 설정"),
            ("settings-openrouter-recording", st(recording), Theme.settingsSize, "\(Brand.name) 설정"),
            ("settings-notready", st(m(.openrouter, key: "", step: 0), ready: false), Theme.settingsSize, "\(Brand.name) 설정"),
            ("picker-openai", AnyView(ModelPickerList(provider: .openai, selection: .constant("")) {}.background(Surface.page)), CGSize(width: 420, height: 470), ""),
            ("picker-openrouter", AnyView(ModelPickerList(provider: .openrouter, selection: .constant(""), close: {}, initialQuery: "gem").background(Surface.page)), CGSize(width: 420, height: 470), ""),
        ]
        if let rep = capture(AnyView(MenuBarHintView {}), size: CGSize(width: 260, height: 132), title: nil, wait: 0.3) {
            write(rep, out.appendingPathComponent("menubar-hint.png"))
        }
        if let rep = capture(AnyView(UpdateBannerView(version: "1.2.2", get: {}, later: {})), size: CGSize(width: 320, height: 152), title: nil, wait: 0.3) {
            write(rep, out.appendingPathComponent("update-banner.png"))
        }
        for (name, view, size, title) in shots {
            if let rep = capture(view, size: size, title: title, wait: 0.5) { write(rep, out.appendingPathComponent("\(name).png")) }
        }

        // 1단계 데모: 장면 이어 붙이기 → PNG 여러 장 + 움직이는 GIF
        let demoDir = out.appendingPathComponent("demo")
        try? FileManager.default.removeItem(at: demoDir)
        try? FileManager.default.createDirectory(at: demoDir, withIntermediateDirectories: true)
        var picked: [(DemoFrame, Double)] = []
        for f in DemoScript.frames() {
            // 글자 치는 장면은 세 글자마다 한 장으로 묶습니다.
            if f.caption == 0, f.duration < 0.1, let last = picked.last, last.0.caption == 0, last.0.duration < 0.1,
               f.field.count % 3 != 0 {
                picked[picked.count - 1].1 += f.duration
                picked[picked.count - 1].0 = f
                continue
            }
            picked.append((f, f.duration))
        }
        let demoSize = CGSize(width: 554, height: 388)
        var gifFrames: [(CGImage, Double)] = []
        for (n, (f, d)) in picked.enumerated() {
            let v = AnyView(DemoView(hotKey: .default, fixedFrame: f))
            guard let rep = capture(v, size: demoSize, title: nil, wait: 0.15) else { continue }
            write(rep, demoDir.appendingPathComponent(String(format: "frame-%03d.png", n + 1)))
            if let cg = rep.cgImage { gifFrames.append((cg, d)) }
        }
        writeGIF(gifFrames, to: out.appendingPathComponent("onboarding-1-demo.gif"))
        print("gallery: \(out.path)")
        exit(0)
    }

    /// SwiftUI 뷰를 화면 밖 창에 띄워 그립니다 (창은 투명이라 보이지 않음).
    private static func capture(_ view: AnyView, size: CGSize, title: String?, wait: Double) -> NSBitmapImageRep? {
        let chrome = (title ?? "").isEmpty == false
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: chrome ? [.titled, .closable] : [.borderless], backing: .buffered, defer: false)
        if chrome { WindowChrome.apply(w, title: title!, size: size) }
        w.appearance = NSAppearance(named: .aqua)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.sizingOptions = []                 // 제목 막대 자리만큼 창이 커지지 않도록
        w.contentView = host
        if chrome {
            w.setFrame(NSRect(origin: .zero, size: size), display: false)
            // 화면 밖에서는 창 단추가 검은 점으로 그려져서, 숨기고 시안처럼 옅은 점 세 개를 직접 그립니다.
            for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { w.standardWindowButton(b)?.isHidden = true }
        }
        w.alphaValue = 0
        w.orderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        let v = w.contentView!.superview ?? w.contentView!
        v.layoutSubtreeIfNeeded()
        v.displayIfNeeded()
        let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)
        if let rep { v.cacheDisplay(in: v.bounds, to: rep) }
        w.orderOut(nil)
        guard chrome, let rep else { return rep }
        return windowShape(rep, size: size)
    }

    /// 창 그림: 둥근 모서리(16pt) 밖은 투명, 왼쪽 위에 옅은 창 단추 세 개.
    private static func windowShape(_ src: NSBitmapImageRep, size: CGSize) -> NSBitmapImageRep {
        let scale = CGFloat(src.pixelsWide) / size.width
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: src.pixelsWide, pixelsHigh: src.pixelsHigh,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return src }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x: scale, y: scale)
        let bounds = NSRect(origin: .zero, size: size)
        NSBezierPath(roundedRect: bounds, xRadius: 16, yRadius: 16).addClip()
        src.draw(in: bounds)
        NSColor.white.withAlphaComponent(0.34).setFill()
        for i in 0..<3 {
            NSBezierPath(ovalIn: NSRect(x: 18 + CGFloat(i) * 20, y: size.height - 16 - 12, width: 12, height: 12)).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private static func write(_ rep: NSBitmapImageRep, _ url: URL) {
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    private static func writeGIF(_ frames: [(CGImage, Double)], to url: URL) {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "com.compuserve.gif" as CFString, frames.count, nil) else { return }
        CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for (img, d) in frames {
            CGImageDestinationAddImage(dest, img, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: d,
                                                                                   kCGImagePropertyGIFUnclampedDelayTime: d]] as CFDictionary)
        }
        CGImageDestinationFinalize(dest)
    }

    /// 뷰를 PNG로. 패널은 옅은 회색 바탕 위에 그림자를 넣어 실제로 뜬 모양에 가깝게 그립니다.
    private static func save(view: NSView, to url: URL, shadowed: Bool) {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let scale: CGFloat = 2
        let b = view.bounds
        let pad: CGFloat = shadowed ? 32 : 0
        let px = NSSize(width: (b.width + 2 * pad) * scale, height: (b.height + 2 * pad) * scale)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(px.width), pixelsHigh: Int(px.height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return }
        let cg = ctx.cgContext
        cg.scaleBy(x: scale, y: scale)
        if shadowed {
            cg.setFillColor(NSColor(srgbRed: 0xE9 / 255, green: 0xE9 / 255, blue: 0xEB / 255, alpha: 1).cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: b.width + 2 * pad, height: b.height + 2 * pad))
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: -12), blur: 32, color: NSColor.black.withAlphaComponent(0.14).cgColor)
            cg.setFillColor(NSColor.white.cgColor)
            cg.addPath(CGPath(roundedRect: CGRect(x: pad, y: pad, width: b.width, height: b.height),
                              cornerWidth: Theme.panelCornerRadius, cornerHeight: Theme.panelCornerRadius, transform: nil))
            cg.fillPath()
            cg.restoreGState()
        }
        if let shot = view.bitmapImageRepForCachingDisplay(in: b) {
            view.cacheDisplay(in: b, to: shot)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = ctx
            if shadowed {
                NSBezierPath(roundedRect: NSRect(x: pad, y: pad, width: b.width, height: b.height),
                             xRadius: Theme.panelCornerRadius, yRadius: Theme.panelCornerRadius).addClip()
            }
            shot.draw(in: NSRect(origin: shadowed ? NSPoint(x: pad, y: pad) : .zero, size: b.size))
            NSGraphicsContext.restoreGraphicsState()
        }
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
