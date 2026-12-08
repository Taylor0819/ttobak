import AppKit
import ImageIO
import SwiftUI
import TabSpellCore

/// 화면 미리보기: TABSPELL_GALLERY=<폴더>로 실행하면 모든 화면을 화면 밖에 그려 PNG로 저장하고 끝납니다.
/// 단축키·메뉴바·키체인·손쉬운 사용은 건드리지 않습니다 (디자인 확인 전용).
@MainActor
enum Gallery {
    static func run(into dir: String) {
        let out = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        // 패널 상태들
        let panel = Panel()
        panel.offscreen = true
        let src = "안녕 하세요. 오늘 날씨가 좋내요. 회의는 3시 에 시작 할께요."
        let fixed = "안녕하세요. 오늘 날씨가 좋네요. 회의는 3시에 시작할게요."
        let refined = "안녕하세요. 오늘은 날씨가 참 좋네요. 회의는 3시에 시작하겠습니다."
        let hk = HotKeySpec.default.display
        let panels: [(String, () -> Void)] = [
            ("panel-1-loading", { panel.showLoading(.correct, hotKey: hk) }),
            ("panel-2-correct", { panel.showResult(.correct, source: src, result: fixed, hotKey: hk, otherReady: false) }),
            ("panel-3-refine", { panel.showResult(.refine, source: src, result: refined, hotKey: hk, otherReady: true) }),
            ("panel-4-clean", { panel.showResult(.correct, source: fixed, result: fixed, hotKey: hk, otherReady: false) }),
            ("panel-5-error", { panel.showMessage("OpenAI 키가 올바르지 않습니다. 설정을 확인해 주세요.", isError: true, mode: .correct) }),
            ("panel-6-notice", { panel.showMessage("입력창을 찾지 못했어요. 글을 쓰는 칸을 클릭한 뒤 다시 눌러 주세요.", isError: false) }),
        ]
        for (name, show) in panels {
            show()
            save(view: panel.window.contentView!, to: out.appendingPathComponent("\(name).png"), shadowed: true)
        }
        panel.hide()

        // OpenRouter 목록을 받아 둔 뒤 그립니다 (공개 목록, 키 없음).
        OpenRouterCatalog.shared.loadIfNeeded()
        let deadline = Date().addingTimeInterval(10)
        while OpenRouterCatalog.shared.loading && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }

        // 처음 안내: 각 장면마다 모델 상태를 따로 둡니다.
        func m(_ p: Provider, key: String, step: Int, check: SettingsModel.KeyCheck = .unchecked) -> SettingsModel {
            let x = SettingsModel(preview: p, key: key)
            x.onboardingStep = step
            x.check = check
            return x
        }
        let key = "sk-proj-previewpreviewpreview"   // 가짜 키 (점으로만 보임)
        func ob(_ x: SettingsModel, trusted: Bool) -> AnyView {
            AnyView(OnboardingView(model: x, finish: { _ in }, demoFrame: DemoScript.still, trustedOverride: trusted))
        }
        let win = Theme.onboardingSize
        let shots: [(String, AnyView, CGSize, String)] = [
            ("onboarding-1", ob(m(.openai, key: key, step: 0), trusted: false), win, "\(Brand.name) 시작하기"),
            ("onboarding-2-off", ob(m(.openai, key: key, step: 1), trusted: false), win, "\(Brand.name) 시작하기"),
            ("onboarding-2-on", ob(m(.openai, key: key, step: 1), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-3", ob(m(.openai, key: key, step: 2), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-3-ok", ob(m(.openai, key: key, step: 2, check: .ok), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-3b-openrouter", ob(m(.openrouter, key: "", step: 2), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-4", ob(m(.openai, key: key, step: 3), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-5-ready", ob(m(.openai, key: key, step: 4, check: .ok), trusted: true), win, "\(Brand.name) 시작하기"),
            ("onboarding-5-notyet", ob(m(.openai, key: key, step: 4), trusted: false), win, "\(Brand.name) 시작하기"),
            ("settings-openai", AnyView(SettingsView(model: m(.openai, key: key, step: 0, check: .ok))), Theme.settingsSize, "\(Brand.name) 설정"),
            ("settings-openrouter", AnyView(SettingsView(model: m(.openrouter, key: "", step: 0))), Theme.settingsSize, "\(Brand.name) 설정"),
            ("picker-openai", AnyView(ModelPickerList(provider: .openai, selection: .constant("")) {}), CGSize(width: 440, height: 330), "모델 고르기 (설정의 ‘바꾸기…’ 팝오버)"),
            ("picker-openrouter", AnyView(ModelPickerList(provider: .openrouter, selection: .constant("")) {}), CGSize(width: 440, height: 480), "모델 고르기 (설정의 ‘바꾸기…’ 팝오버)"),
        ]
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
        let demoSize = CGSize(width: 640, height: 330)
        var gifFrames: [(CGImage, Double)] = []
        for (n, (f, d)) in picked.enumerated() {
            let v = AnyView(DemoView(hotKey: .default, fixedFrame: f).padding(20).background(Color.white))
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
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: title == nil ? [.borderless] : [.titled, .closable], backing: .buffered, defer: false)
        w.title = title ?? ""
        w.appearance = NSAppearance(named: .aqua)
        w.contentView = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        w.alphaValue = 0
        w.orderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        let v = w.contentView!.superview ?? w.contentView!
        v.layoutSubtreeIfNeeded()
        v.displayIfNeeded()
        let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)
        if let rep { v.cacheDisplay(in: v.bounds, to: rep) }
        w.orderOut(nil)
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
