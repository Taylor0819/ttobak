import AppKit
import TabSpellCore

// MARK: - 작은 부품

/// 키 모양 (SF Mono). primary = 쪽빛으로 채움 (Tab만).
final class KeyCapView: NSView {
    private let label = NSTextField(labelWithString: "")

    init(_ text: String, primary: Bool = false) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Theme.keyCornerRadius
        layer?.borderWidth = 1
        layer?.backgroundColor = (primary ? Theme.accent : NSColor.white).cgColor
        layer?.borderColor = (primary ? Theme.accent : Theme.keyBorder).cgColor
        label.stringValue = text
        label.font = Theme.keyFont
        label.textColor = primary ? .white : Theme.ink
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 17),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// 맞춤법 | AI 정제 막대. 지금 쪽이 쪽빛으로 차 있습니다.
final class SegmentView: NSView {
    private let left = NSTextField(labelWithString: Mode.correct.label)
    private let right = NSTextField(labelWithString: Mode.refine.label)
    private let leftBG = NSView(), rightBG = NSView()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Theme.segmentCornerRadius
        layer?.backgroundColor = Theme.segmentBackground.cgColor
        let stack = NSStackView()
        stack.spacing = 0
        stack.edgeInsets = NSEdgeInsets(top: 2, left: 2, bottom: 2, right: 2)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        for (bg, l) in [(leftBG, left), (rightBG, right)] {
            bg.wantsLayer = true
            bg.layer?.cornerRadius = 5
            l.font = Theme.segmentFont
            l.translatesAutoresizingMaskIntoConstraints = false
            bg.addSubview(l)
            NSLayoutConstraint.activate([
                l.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 11),
                l.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -11),
                l.topAnchor.constraint(equalTo: bg.topAnchor, constant: 1),
                l.bottomAnchor.constraint(equalTo: bg.bottomAnchor, constant: -1),
            ])
            stack.addArrangedSubview(bg)
        }
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor), stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func select(_ mode: Mode) {
        for (bg, l, m) in [(leftBG, left, Mode.correct), (rightBG, right, Mode.refine)] {
            let on = m == mode
            bg.layer?.backgroundColor = (on ? Theme.accent : .clear).cgColor
            bg.shadow = nil
            l.textColor = on ? .white : Theme.ink2
        }
    }
}

/// 원 안의 기호 (고칠 곳 없음 = 쪽빛 원에 체크, 오류 = 회색 테두리에 !)
final class BadgeView: NSView {
    init(ok: Bool) {
        super.init(frame: .zero)
        wantsLayer = true
        let size: CGFloat = ok ? 22 : 20
        layer?.cornerRadius = size / 2
        if ok {
            layer?.backgroundColor = Theme.accent.cgColor
        } else {
            layer?.borderWidth = 1.5
            layer?.borderColor = Theme.errorRing.cgColor
        }
        let mark: NSView
        if ok, let img = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .heavy)) {
            let iv = NSImageView(image: img)
            iv.contentTintColor = .white
            mark = iv
        } else {
            let l = NSTextField(labelWithString: "!")
            l.font = .systemFont(ofSize: 11, weight: .bold)
            l.textColor = NSColor(srgbRed: 0x63 / 255, green: 0x63 / 255, blue: 0x66 / 255, alpha: 1)
            mark = l
        }
        mark.translatesAutoresizingMaskIntoConstraints = false
        addSubview(mark)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size), heightAnchor.constraint(equalToConstant: size),
            mark.centerXAnchor.constraint(equalTo: centerXAnchor), mark.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

private func label(_ s: String, font: NSFont, color: NSColor, wrap: Bool = false) -> NSTextField {
    let l = wrap ? NSTextField(wrappingLabelWithString: s) : NSTextField(labelWithString: s)
    l.font = font
    l.textColor = color
    l.isSelectable = false
    return l
}

private func hstack(_ views: [NSView], spacing: CGFloat, align: NSLayoutConstraint.Attribute = .centerY) -> NSStackView {
    let s = NSStackView(views: views)
    s.orientation = .horizontal
    s.spacing = spacing
    s.alignment = align
    return s
}

// MARK: - 패널

/// 입력창 바로 아래에 뜨는 흰 패널(시안 ② 쪽빛). 포커스를 가져가지 않습니다.
final class Panel {
    enum Content {
        case loading(Mode)
        case result(mode: Mode, source: String, result: String, otherReady: Bool)
        case message(String, isError: Bool, mode: Mode?)
    }

    private let panel: NSPanel
    private let card = NSView()
    private let stack = NSStackView()
    private var anchor: (field: CGRect?, caret: CGRect?, mouse: CGPoint) = (nil, nil, .zero)
    var hotKeyText = "⌃⌥K"
    /// 화면 밖에 그리기 (스냅숏 전용).
    var offscreen = false

    var isVisible: Bool { panel.isVisible }
    var frame: NSRect { panel.frame }
    var window: NSWindow { panel }

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Theme.panelWidth, height: 120),
                        styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: .aqua)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.panelBackground.cgColor
        card.layer?.cornerRadius = Theme.panelCornerRadius
        card.layer?.masksToBounds = true
        card.layer?.borderWidth = 0.5
        card.layer?.borderColor = NSColor.black.withAlphaComponent(0.15).cgColor
        panel.contentView = card

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor),
            stack.widthAnchor.constraint(equalToConstant: Theme.panelWidth),
        ])
    }

    func setAnchor(field: CGRect?, caret: CGRect?) { anchor = (field, caret, NSEvent.mouseLocation) }

    func showLoading(_ mode: Mode, hotKey: String) { hotKeyText = hotKey; show(.loading(mode)) }
    func showResult(_ mode: Mode, source: String, result: String, hotKey: String, otherReady: Bool) {
        hotKeyText = hotKey
        show(.result(mode: mode, source: source, result: result, otherReady: otherReady))
    }
    func showMessage(_ text: String, isError: Bool, mode: Mode? = nil) { show(.message(text, isError: isError, mode: mode)) }
    func hide() { panel.orderOut(nil) }

    // MARK: 그리기

    func show(_ content: Content) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        // 머리줄: 맞춤법 | AI 정제 + 전환 키
        let mode: Mode? = {
            switch content {
            case .loading(let m): return m
            case .result(let m, _, _, _): return m
            case .message(_, _, let m): return m
            }
        }()
        let head = NSView()
        let segment = SegmentView()
        segment.select(mode ?? .correct)
        let headRow: NSStackView
        var isError = false
        if case .message(_, let e, _) = content { isError = e }
        if mode == nil {
            headRow = hstack([label(Brand.name, font: Theme.segmentFont, color: Theme.ink2)], spacing: 6)
        } else if isError {
            headRow = hstack([segment], spacing: 6)
        } else {
            let next = (mode ?? .correct).other
            let sw = hstack([KeyCapView(hotKeyText), label("\(next.label)로", font: Theme.switchFont, color: Theme.ink2)], spacing: 5)
            if case .loading = content { sw.alphaValue = 0.4 }   // 요청 중에는 단축키를 받지 않음
            let spacer = NSView()
            spacer.setContentHuggingPriority(.init(1), for: .horizontal)
            headRow = hstack([segment, spacer, sw], spacing: 6)
        }
        add(headRow, to: head, insets: NSEdgeInsets(top: 10, left: 12, bottom: 4, right: 12))
        append(head)

        // 본문 + 아랫줄 상태
        var status = ""
        var showTab = false
        var spinning = false
        switch content {
        case .loading(let m):
            append(skeleton())
            status = m == .correct ? "맞춤법 확인 중…" : "AI로 다듬는 중…"
            spinning = true
        case .result(let m, let source, let result, _):
            let ops = Diff.compute(source, result)
            let changes = Diff.changeCount(ops)
            if changes == 0 {
                let row = hstack([BadgeView(ok: true),
                                  label(m == .correct ? "고칠 곳이 없어요." : "다듬을 곳이 없어요.", font: Theme.bodyFont, color: Theme.ink)],
                                 spacing: 10)
                append(padded(row, NSEdgeInsets(top: 8, left: Theme.panelBodyInsetX, bottom: 14, right: Theme.panelBodyInsetX)))
                status = m == .correct ? "맞춤법·띄어쓰기 모두 맞음" : ""
            } else {
                append(textBody(render(ops, showDeletions: m == .correct)))
                status = m == .correct ? "\(changes)곳 고침" : "다듬은 글"
                showTab = true
            }
        case .message(let text, let error, _):
            let msg = label(text, font: Theme.messageFont, color: Theme.ink, wrap: true)
            msg.preferredMaxLayoutWidth = Theme.panelWidth - 2 * Theme.panelBodyInsetX - 30
            let row = hstack([BadgeView(ok: false), msg], spacing: 10, align: .top)
            if !error { row.arrangedSubviews.first?.isHidden = true }
            append(padded(row, NSEdgeInsets(top: 8, left: Theme.panelBodyInsetX, bottom: 14, right: Theme.panelBodyInsetX)))
        }
        append(foot(status: status, spinning: spinning, showTab: showTab))
        present()
    }

    private func append(_ v: NSView) {
        stack.addArrangedSubview(v)
        v.translatesAutoresizingMaskIntoConstraints = false
        v.widthAnchor.constraint(equalToConstant: Theme.panelWidth).isActive = true
    }

    private func add(_ child: NSView, to parent: NSView, insets: NSEdgeInsets) {
        child.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(child)
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: insets.left),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -insets.right),
            child.topAnchor.constraint(equalTo: parent.topAnchor, constant: insets.top),
            child.bottomAnchor.constraint(equalTo: parent.bottomAnchor, constant: -insets.bottom),
        ])
    }

    private func padded(_ child: NSView, _ insets: NSEdgeInsets) -> NSView {
        let v = NSView()
        child.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(child)
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: insets.left),
            child.trailingAnchor.constraint(lessThanOrEqualTo: v.trailingAnchor, constant: -insets.right),
            child.topAnchor.constraint(equalTo: v.topAnchor, constant: insets.top),
            child.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -insets.bottom),
        ])
        return v
    }

    /// 불러오는 중: 옅은 쪽빛 줄 두 개가 반짝입니다.
    private func skeleton() -> NSView {
        let v = NSView()
        let widths: [CGFloat] = [0.96, 0.62]
        let inner = Theme.panelWidth - 2 * Theme.panelBodyInsetX
        var y: CGFloat = 0
        var bars: [NSView] = []
        for w in widths {
            let bar = NSView()
            bar.wantsLayer = true
            bar.layer?.cornerRadius = 5
            bar.layer?.backgroundColor = Theme.accentTint.cgColor
            bar.translatesAutoresizingMaskIntoConstraints = false
            v.addSubview(bar)
            NSLayoutConstraint.activate([
                bar.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: Theme.panelBodyInsetX),
                bar.topAnchor.constraint(equalTo: v.topAnchor, constant: 10 + y),
                bar.widthAnchor.constraint(equalToConstant: inner * w),
                bar.heightAnchor.constraint(equalToConstant: 10),
            ])
            y += 18
            bars.append(bar)
        }
        v.heightAnchor.constraint(equalToConstant: 10 + y + 6).isActive = true
        for (i, bar) in bars.enumerated() {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 1.0; a.toValue = 0.45
            a.duration = 0.6; a.autoreverses = true; a.repeatCount = .infinity
            a.beginTime = CACurrentMediaTime() + Double(i) * 0.15
            bar.layer?.add(a, forKey: "shimmer")
        }
        return v
    }

    private func textBody(_ attr: NSAttributedString) -> NSView {
        let inner = Theme.panelWidth - 2 * Theme.panelBodyInsetX
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: inner, height: 10))
        tv.isEditable = false
        tv.isSelectable = false
        tv.drawsBackground = false
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = true
        tv.textStorage?.setAttributedString(attr)
        tv.layoutManager?.ensureLayout(for: tv.textContainer!)
        let h = ceil(tv.layoutManager?.usedRect(for: tv.textContainer!).height ?? 20)
        let scroll = NSScrollView()
        scroll.documentView = tv
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = h > Theme.panelMaxBodyHeight
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        tv.frame.size = NSSize(width: inner, height: h)
        scroll.heightAnchor.constraint(equalToConstant: min(h, Theme.panelMaxBodyHeight)).isActive = true
        return padded(scroll, NSEdgeInsets(top: 6, left: Theme.panelBodyInsetX, bottom: 12, right: Theme.panelBodyInsetX))
            .withWidth(inner, of: scroll)
    }

    private func foot(status: String, spinning: Bool, showTab: Bool) -> NSView {
        let v = NSView()
        v.wantsLayer = true
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = Theme.footLine.cgColor
        line.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(line)

        var left: [NSView] = []
        if spinning {
            let sp = NSProgressIndicator()
            sp.style = .spinning
            sp.controlSize = .mini
            sp.startAnimation(nil)
            left.append(sp)
        }
        left.append(label(status, font: Theme.smallFont, color: Theme.ink2))
        var keys: [NSView] = []
        if showTab {
            keys += [KeyCapView("Tab", primary: true), label("적용", font: Theme.smallFont, color: Theme.ink2)]
            let gap = NSView(); gap.widthAnchor.constraint(equalToConstant: 6).isActive = true
            keys.append(gap)
        }
        keys += [KeyCapView("Esc"), label("닫기", font: Theme.smallFont, color: Theme.ink2)]
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let row = hstack([hstack(left, spacing: 6), spacer, hstack(keys, spacing: 6)], spacing: 6)
        row.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(row)
        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: v.topAnchor),
            line.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            line.heightAnchor.constraint(equalToConstant: 1),
            row.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -12),
            row.topAnchor.constraint(equalTo: v.topAnchor, constant: 7),
            row.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -8),
            v.heightAnchor.constraint(greaterThanOrEqualToConstant: 34),
        ])
        return v
    }

    /// 고친 글자 = 쪽빛 글자 + 옅은 쪽빛 바탕 · 지운 글자 = 쪽빛 55% 취소선 ·
    /// 띄어 씀 = 옅은 칸 + 밑줄 · 붙여 씀 = 가는 세로 막대
    private func render(_ ops: [DiffOp], showDeletions: Bool) -> NSAttributedString {
        let para = NSMutableParagraphStyle()
        para.lineHeightMultiple = 1.25
        para.lineBreakStrategy = .hangulWordPriority
        let base: [NSAttributedString.Key: Any] = [.font: Theme.bodyFont, .foregroundColor: Theme.ink, .paragraphStyle: para]
        let out = NSMutableAttributedString()
        for op in ops {
            switch op {
            case .equal(let s):
                out.append(NSAttributedString(string: s, attributes: base))
            case .insert(let s):
                var a = base
                a[.backgroundColor] = Theme.accentTint
                if s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    a[.underlineStyle] = NSUnderlineStyle.thick.rawValue
                    a[.underlineColor] = Theme.accent
                } else {
                    a[.foregroundColor] = Theme.accent
                    a[.font] = Theme.bodyMediumFont
                }
                out.append(NSAttributedString(string: s, attributes: a))
            case .delete(let s):
                guard showDeletions else { continue }
                if s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    var a = base
                    a[.foregroundColor] = Theme.accent.withAlphaComponent(0.6)
                    a[.font] = NSFont.systemFont(ofSize: 13, weight: .light)
                    out.append(NSAttributedString(string: "|", attributes: a))
                } else {
                    var a = base
                    a[.foregroundColor] = Theme.accent.withAlphaComponent(0.55)
                    a[.font] = Theme.deletedFont
                    a[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                    out.append(NSAttributedString(string: s, attributes: a))
                }
            }
        }
        return out
    }

    private func present() {
        card.layoutSubtreeIfNeeded()
        let height = ceil(stack.fittingSize.height)
        let size = NSSize(width: Theme.panelWidth, height: height)
        let frame = offscreen ? NSRect(origin: NSPoint(x: -6000, y: -6000), size: size) : placement(size: size)
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }

    /// 입력창 바로 아래. 화면 밖으로 나가면 커서 줄 아래, 그래도 안 되면 위쪽에 둡니다.
    private func placement(size: NSSize) -> NSRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        func cocoa(_ r: CGRect) -> NSRect { NSRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height) }
        let gap = Theme.panelGapBelowField

        var candidates: [NSRect] = []
        if let f = anchor.field, f.height < 400 { candidates.append(cocoa(f)) }
        if let c = anchor.caret { candidates.append(cocoa(c)) }
        if let f = anchor.field { candidates.append(cocoa(f)) }
        if candidates.isEmpty { candidates.append(NSRect(origin: anchor.mouse, size: .zero)) }

        func visible(for target: NSRect) -> NSRect {
            let screen = NSScreen.screens.first { $0.frame.intersects(target.insetBy(dx: -1, dy: -1)) } ?? NSScreen.main
            return screen?.visibleFrame ?? .zero
        }
        func clampX(_ target: NSRect, _ vis: NSRect) -> CGFloat {
            max(vis.minX + 4, min(target.minX, vis.maxX - size.width - 4))
        }
        for target in candidates {
            let vis = visible(for: target)
            let below = target.minY - gap - size.height
            if below >= vis.minY { return NSRect(x: clampX(target, vis), y: below, width: size.width, height: size.height) }
        }
        let target = candidates.first!
        let vis = visible(for: target)
        let above = min(target.maxY + gap, vis.maxY - size.height)
        return NSRect(x: clampX(target, vis), y: max(above, vis.minY), width: size.width, height: size.height)
    }
}

private extension NSView {
    func withWidth(_ w: CGFloat, of child: NSView) -> NSView {
        child.widthAnchor.constraint(equalToConstant: w).isActive = true
        return self
    }
}
