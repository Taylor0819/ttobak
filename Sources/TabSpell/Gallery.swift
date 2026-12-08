import AppKit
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

        // 처음 안내 5단계 (+ OpenRouter, 키 확인 성공)
        let oa = SettingsModel(preview: .openai, key: "sk-proj-previewpreviewpreview")
        let or = SettingsModel(preview: .openrouter, key: "")
        var shots: [(String, AnyView, CGSize)] = []
        for i in 0..<5 {
            shots.append(("onboarding-\(i + 1)", AnyView(onboarding(oa, step: i)), Theme.onboardingSize))
        }
        shots.append(("onboarding-3b-openrouter", AnyView(onboarding(or, step: 2)), Theme.onboardingSize))
        shots.append(("settings-openai", AnyView(SettingsView(model: oa)), Theme.settingsSize))
        shots.append(("settings-openrouter", AnyView(SettingsView(model: or)), Theme.settingsSize))
        shots.append(("picker-openai", AnyView(ModelPickerList(provider: .openai, selection: .constant("")) {}), CGSize(width: 440, height: 330)))
        shots.append(("picker-openrouter", AnyView(ModelPickerList(provider: .openrouter, selection: .constant("")) {}), CGSize(width: 440, height: 480)))

        // OpenRouter 목록을 받아 둔 뒤 그립니다 (공개 목록, 키 없음).
        OpenRouterCatalog.shared.loadIfNeeded()
        let deadline = Date().addingTimeInterval(10)
        while OpenRouterCatalog.shared.loading && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }

        for (name, view, size) in shots {
            if name.hasPrefix("onboarding-"), let n = Int(name.dropFirst(11).prefix(1)) {
                oa.onboardingStep = n - 1; or.onboardingStep = n - 1
            }
            oa.check = (name == "onboarding-5" || name == "settings-openai") ? .ok : .unchecked
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable],
                             backing: .buffered, defer: false)
            w.title = name.hasPrefix("settings") ? "\(Brand.name) 설정"
                : name.hasPrefix("picker") ? "모델 고르기 (설정의 ‘바꾸기…’ 팝오버)" : "\(Brand.name) 시작하기"
            w.appearance = NSAppearance(named: .aqua)
            w.contentView = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
            w.alphaValue = 0
            w.orderFront(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            save(view: w.contentView!.superview ?? w.contentView!, to: out.appendingPathComponent("\(name).png"), shadowed: false)
            w.orderOut(nil)
        }
        print("gallery: \(out.path)")
        exit(0)
    }

    @MainActor private static func onboarding(_ m: SettingsModel, step: Int) -> OnboardingView {
        m.onboardingStep = step
        return OnboardingView(model: m, finish: { _ in })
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
