import AppKit
import TtobakCore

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

/// 고칠 곳 없음 = checkmark.circle.fill 20 쪽빛 · 오류 = exclamationmark.circle 18 회색
final class BadgeView: NSImageView {
    init(ok: Bool) {
        super.init(frame: .zero)
        let size: CGFloat = ok ? 20 : 18
        image = NSImage(systemSymbolName: ok ? "checkmark.circle.fill" : "exclamationmark.circle", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .regular))
        contentTintColor = ok ? Theme.accent : Theme.errorRing
        setContentHuggingPriority(.required, for: .horizontal)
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

/// 패널 위의 말투 칩 하나. 채워진 것이 지금 말투.
private final class ChipButton: NSButton {
    private var onClick: () -> Void = {}
    convenience init(_ title: String, on: Bool, onClick: @escaping () -> Void) {
        self.init(frame: .zero)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 11
        layer?.backgroundColor = (on ? Theme.accent : Theme.accentWash).cgColor
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 11.5, weight: on ? .semibold : .medium),
            .foregroundColor: on ? NSColor.white : Theme.ink2])
        target = self
        action = #selector(clicked)
        self.onClick = onClick
        setAccessibilityLabel(on ? "\(title), 선택됨" : title)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 22).isActive = true
        widthAnchor.constraint(equalToConstant: ceil(attributedTitle.size().width) + 18).isActive = true
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    @objc private func clicked() { onClick() }
}

/// AI 정제 쪽에 보이는 말투 줄의 상태.
struct ToneBar: Equatable {
    var tones: [Tone]
    var selected: Tone
    var isDefault: Bool      // 지금 말투가 기본값인지 (아니면 ‘기본으로’가 보임)
    var note: String? = nil  // 이 맥의 말투 파일을 쓰는 중이면 아랫줄에 알림
}

// MARK: - 패널 내용 (실제 패널·처음 안내 데모·미리보기가 함께 씀)

enum PanelContent {
    case loading(Mode)
    case streaming(Mode, String)
    case result(mode: Mode, source: String, result: String, otherReady: Bool)
    case message(String, isError: Bool, mode: Mode?)
}

/// 앱이 앞에 있지 않아도 첫 클릭을 받는 글자 버튼 (패널은 포커스를 가져가지 않습니다).
private final class LinkButton: NSButton {
    var onClick: () -> Void = {}
    convenience init(_ title: String, onClick: @escaping () -> Void) {
        self.init(frame: .zero)
        isBordered = false
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: Theme.accent])
        target = self
        action = #selector(clicked)
        self.onClick = onClick
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    @objc private func clicked() { onClick() }
}

/// 흰 카드 하나. 내용(상태)을 받아 그립니다.
final class PanelCard: NSView {
    private let stack = NSStackView()
    var hotKeyText = "⌃⌥K"
    /// 크게 보기: 넓고 높은 카드.
    var expanded = false
    var expandedSize = CGSize(width: 760, height: 640)
    var onToggleExpand: () -> Void = {}
    /// nil이면 말투 줄이 없습니다 (처음 안내의 데모).
    var toneBar: ToneBar?
    var onPickTone: (Tone) -> Void = { _ in }
    var onMakeDefault: () -> Void = {}
    var width: CGFloat { expanded ? expandedSize.width : Theme.panelWidth }
    private var maxBodyHeight: CGFloat { expanded ? max(Theme.panelMaxBodyHeight, expandedSize.height - 90) : Theme.panelMaxBodyHeight }
    private var inner: CGFloat { width - 2 * Theme.panelBodyInsetX }
    private var widthConstraint: NSLayoutConstraint!
    private var overflowing = false
    /// 스트리밍 중인 본문. 글자가 올 때마다 카드를 새로 그리지 않고 여기만 바꿉니다.
    private var live: (mode: Mode, view: NSTextView, height: NSLayoutConstraint, width: CGFloat, bar: ToneBar?)?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Theme.panelWidth, height: 120))
        wantsLayer = true
        layer?.backgroundColor = Theme.panelBackground.cgColor
        layer?.cornerRadius = Theme.panelCornerRadius
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor.black.withAlphaComponent(0.15).cgColor
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        widthConstraint = stack.widthAnchor.constraint(equalToConstant: Theme.panelWidth)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            widthConstraint,
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    var fittingHeight: CGFloat { ceil(stack.fittingSize.height) }
    override var intrinsicContentSize: NSSize { NSSize(width: width, height: fittingHeight) }


    func render(_ content: PanelContent) {
        if case .streaming(let m, let text) = content, let live, live.mode == m, live.width == width, live.bar == toneBar {
            update(live.view, live.height, with: text)
            layoutSubtreeIfNeeded()
            return
        }
        live = nil
        overflowing = false
        widthConstraint.constant = width
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        // 머리줄: 맞춤법 | AI 정제 + 전환 키
        let mode: Mode? = {
            switch content {
            case .loading(let m): return m
            case .streaming(let m, _): return m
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
            headRow = hstack([label(Brand.name, font: .systemFont(ofSize: 12, weight: .semibold), color: Theme.ink2)], spacing: 6)
        } else if isError {
            headRow = hstack([segment], spacing: 6)
        } else {
            let next = (mode ?? .correct).other
            let sw = hstack([KeyCapView(hotKeyText),
                             label(next == .correct ? "맞춤법으로" : "AI 정제로", font: Theme.switchFont, color: Theme.ink2)], spacing: 5)
            switch content {
            case .loading, .streaming: sw.alphaValue = 0.4       // 요청 중에는 단축키를 받지 않음
            default: break
            }
            let spacer = NSView()
            spacer.setContentHuggingPriority(.init(1), for: .horizontal)
            var right: [NSView] = [sw]
            if mode == .refine, toneBar != nil {
                let arrows = hstack([KeyCapView("←"), KeyCapView("→"),
                                     label("말투", font: Theme.switchFont, color: Theme.ink2)], spacing: 4)
                let gap = NSView(); gap.widthAnchor.constraint(equalToConstant: 6).isActive = true
                right = [arrows, gap, sw]
            }
            headRow = hstack([segment, spacer] + right, spacing: 6)
        }
        add(headRow, to: head, insets: NSEdgeInsets(top: 10, left: 12, bottom: 4, right: 12))
        append(head)
        if mode == .refine, let toneBar { append(toneRow(toneBar)) }

        // 본문 + 아랫줄 상태
        var status = ""
        var showTab = false
        var spinning = false
        switch content {
        case .loading(let m):
            append(skeleton())
            status = m == .correct ? "맞춤법 확인 중…" : "AI로 다듬는 중…"
            spinning = true
        case .streaming(let m, let text):
            let (view, tv, height) = textBody(streamingText(text))
            append(view)
            live = (m, tv, height, width, toneBar)
            update(tv, height, with: text)
            status = m == .correct ? "고치는 중…" : "다듬는 중…"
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
                // 말투를 바꾼 글은 거의 새로 쓴 글이라, 바뀐 곳을 표시하면 조각조각이 됩니다. 그대로 보여 줍니다.
                let tone = m == .refine ? toneBar?.selected : nil
                let rewritten = tone.map { $0 != .basic } ?? false
                append(textBody(rewritten ? streamingText(result) : render(ops, showDeletions: m == .correct)).view)
                status = m == .correct ? "\(changes)곳 고침" : (rewritten ? "\(tone!.label) 말투로 다시 쓴 글" : "다듬은 글")
                if rewritten, let note = toneBar?.note { status += " · \(note)" }
                showTab = true
            }
        case .message(let text, let error, _):
            let msg = label(text, font: Theme.messageFont, color: Theme.ink, wrap: true)
            msg.preferredMaxLayoutWidth = inner - 30
            let row = hstack([BadgeView(ok: false), msg], spacing: 10, align: .top)
            if !error { row.arrangedSubviews.first?.isHidden = true }
            append(padded(row, NSEdgeInsets(top: 8, left: Theme.panelBodyInsetX, bottom: 14, right: Theme.panelBodyInsetX)))
        }
        // 크게 보기 버튼: 결과가 넘칠 때(또는 이미 크게 보는 중)만.
        var canExpand = false
        if case .result = content { canExpand = expanded || overflowing }
        append(foot(status: status, spinning: spinning, showTab: showTab, canExpand: canExpand))
        layoutSubtreeIfNeeded()
    }

    private func toneRow(_ bar: ToneBar) -> NSView {
        var views: [NSView] = bar.tones.map { t in ChipButton(t.label, on: t == bar.selected) { [weak self] in self?.onPickTone(t) } }
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        views.append(spacer)
        if !bar.isDefault { views.append(LinkButton("기본으로") { [weak self] in self?.onMakeDefault() }) }
        let row = hstack(views, spacing: 4)
        let box = NSView()
        add(row, to: box, insets: NSEdgeInsets(top: 4, left: 12, bottom: 4, right: 12))
        return box
    }

    private func append(_ v: NSView) {
        stack.addArrangedSubview(v)
        v.translatesAutoresizingMaskIntoConstraints = false
        v.widthAnchor.constraint(equalToConstant: width).isActive = true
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
        var y: CGFloat = 0
        var bars: [NSView] = []
        for w in widths {
            let bar = NSView()
            bar.wantsLayer = true
            bar.layer?.cornerRadius = 5
            bar.layer?.backgroundColor = Theme.accentWash.cgColor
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
            let a = CABasicAnimation(keyPath: "backgroundColor")
            a.fromValue = Theme.accentWash.cgColor; a.toValue = Theme.accentTint.cgColor
            a.duration = 0.6; a.autoreverses = true; a.repeatCount = .infinity
            a.beginTime = CACurrentMediaTime() + Double(i) * 0.15
            bar.layer?.add(a, forKey: "shimmer")
        }
        return v
    }

    private func streamingText(_ s: String) -> NSAttributedString {
        let para = NSMutableParagraphStyle()
        para.minimumLineHeight = 25
        para.lineBreakStrategy = .hangulWordPriority
        let shown = s.replacingOccurrences(of: "<text>\n", with: "").replacingOccurrences(of: "\n</text>", with: "")
        return NSAttributedString(string: shown, attributes: [.font: Theme.bodyFont, .foregroundColor: Theme.ink, .paragraphStyle: para])
    }

    /// 새로 온 글을 넣고, 넘치면 맨 아래를 따라갑니다.
    private func update(_ tv: NSTextView, _ height: NSLayoutConstraint, with text: String) {
        tv.textStorage?.setAttributedString(streamingText(text))
        tv.layoutManager?.ensureLayout(for: tv.textContainer!)
        let h = max(25, ceil(tv.layoutManager?.usedRect(for: tv.textContainer!).height ?? 25))
        tv.frame.size.height = h
        height.constant = min(h, maxBodyHeight)
        layoutSubtreeIfNeeded()
        tv.scrollToEndOfDocument(nil)
    }

    private func textBody(_ attr: NSAttributedString) -> (view: NSView, text: NSTextView, height: NSLayoutConstraint) {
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
        overflowing = h > maxBodyHeight
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        tv.frame.size = NSSize(width: inner, height: h)
        let height = scroll.heightAnchor.constraint(equalToConstant: min(h, maxBodyHeight))
        height.isActive = true
        let view = padded(scroll, NSEdgeInsets(top: 6, left: Theme.panelBodyInsetX, bottom: 12, right: Theme.panelBodyInsetX))
            .withWidth(inner, of: scroll)
        return (view, tv, height)
    }

    private func foot(status: String, spinning: Bool, showTab: Bool, canExpand: Bool) -> NSView {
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
        if canExpand {
            left.append(LinkButton(expanded ? "⤡ 작게 보기" : "⤢ 크게 보기") { [weak self] in self?.onToggleExpand() })
        }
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

    /// 고친 글자 = 쪽빛 글자 + 옅은 쪽빛 바탕 · 띄어 씀 = 옅은 칸 + 밑줄 · 붙여 씀 = 가는 세로 막대.
    /// 바뀐 글자(지우고 새로 넣은 곳)는 새 글자만 보여 줍니다 — 옛 글자를 나란히 두면 읽기 어려워서요.
    /// 새 글자 없이 지우기만 한 곳은 작고 옅은 취소선으로 남깁니다 (맞춤법 모드만).
    private func render(_ ops: [DiffOp], showDeletions: Bool) -> NSAttributedString {
        let para = NSMutableParagraphStyle()
        para.minimumLineHeight = 25
        para.lineBreakStrategy = .hangulWordPriority
        let base: [NSAttributedString.Key: Any] = [.font: Theme.bodyFont, .foregroundColor: Theme.ink, .paragraphStyle: para]
        func isBlank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        func isInsert(_ i: Int) -> Bool {
            guard ops.indices.contains(i), case .insert(let t) = ops[i] else { return false }
            return !isBlank(t)
        }
        let out = NSMutableAttributedString()
        for (i, op) in ops.enumerated() {
            switch op {
            case .equal(let s):
                out.append(NSAttributedString(string: s, attributes: base))
            case .insert(let s):
                var a = base
                a[.backgroundColor] = Theme.accentTint
                if isBlank(s) {
                    a[.underlineStyle] = NSUnderlineStyle.thick.rawValue
                    a[.underlineColor] = Theme.accent
                } else {
                    a[.foregroundColor] = Theme.accent
                    a[.font] = Theme.bodyMediumFont
                }
                out.append(NSAttributedString(string: s, attributes: a))
            case .delete(let s):
                guard showDeletions else { continue }
                if isBlank(s) {
                    out.append(spaceBar(base))
                } else if !(isInsert(i - 1) || isInsert(i + 1)) {
                    var a = base
                    a[.foregroundColor] = Theme.accent.withAlphaComponent(0.45)
                    a[.font] = Theme.deletedFont
                    a[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                    out.append(NSAttributedString(string: s, attributes: a))
                }
            }
        }
        return out
    }

    /// 붙여 쓴 자리: 2×14 쪽빛 60% 막대.
    private func spaceBar(_ base: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let size = NSSize(width: 6, height: 14)
        let img = NSImage(size: size, flipped: false) { _ in
            Theme.accent.withAlphaComponent(0.6).setFill()
            NSBezierPath(roundedRect: NSRect(x: 2, y: 0, width: 2, height: 14), xRadius: 1, yRadius: 1).fill()
            return true
        }
        let att = NSTextAttachment()
        att.image = img
        att.bounds = NSRect(x: 0, y: -2, width: size.width, height: size.height)
        let s = NSMutableAttributedString(attachment: att)
        s.addAttributes([.paragraphStyle: base[.paragraphStyle]!], range: NSRange(location: 0, length: s.length))
        return s
    }

}

// MARK: - 패널

/// 입력창 바로 아래에 뜨는 흰 패널(시안 ② 쪽빛). 포커스를 가져가지 않습니다.
final class Panel {
    typealias Content = PanelContent

    private let panel: NSPanel
    private let card = PanelCard()
    private var anchor: (field: CGRect?, caret: CGRect?, mouse: CGPoint) = (nil, nil, .zero)
    private var shown: PanelContent?
    var hotKeyText = "⌃⌥K"
    var toneBar: ToneBar?
    var onPickTone: (Tone) -> Void = { _ in }
    var onMakeDefault: () -> Void = {}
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
        panel.contentView = card
        card.onPickTone = { [weak self] t in self?.onPickTone(t) }
        card.onMakeDefault = { [weak self] in self?.onMakeDefault() }
        card.onToggleExpand = { [weak self] in
            guard let self, let content = self.shown else { return }
            self.card.expanded.toggle()
            self.show(content)
        }
    }

    func setAnchor(field: CGRect?, caret: CGRect?) { anchor = (field, caret, NSEvent.mouseLocation) }

    func showLoading(_ mode: Mode, hotKey: String) { hotKeyText = hotKey; show(.loading(mode)) }
    func showStreaming(_ mode: Mode, text: String, hotKey: String) { hotKeyText = hotKey; show(.streaming(mode, text)) }
    func showResult(_ mode: Mode, source: String, result: String, hotKey: String, otherReady: Bool) {
        hotKeyText = hotKey
        show(.result(mode: mode, source: source, result: result, otherReady: otherReady))
    }
    func showMessage(_ text: String, isError: Bool, mode: Mode? = nil) { show(.message(text, isError: isError, mode: mode)) }
    func hide() {
        card.expanded = false
        panel.orderOut(nil)
    }

    /// 말투 줄만 바뀌었을 때 지금 내용을 다시 그립니다.
    func refresh() { if let shown { show(shown) } }

    func show(_ content: Content) {
        shown = content
        card.hotKeyText = hotKeyText
        card.toneBar = toneBar
        let screen = anchorScreen.visibleFrame
        card.expandedSize = CGSize(width: min(760, screen.width - 40), height: min(720, screen.height - 40))
        card.render(content)
        present()
    }

    private func present() {
        let height = card.fittingHeight
        let size = NSSize(width: card.width, height: height)
        let frame: NSRect
        if offscreen {
            frame = NSRect(origin: NSPoint(x: -6000, y: -6000), size: size)
        } else if card.expanded {
            let vis = anchorScreen.visibleFrame      // 크게 보기는 화면 가운데
            frame = NSRect(x: vis.midX - size.width / 2, y: max(vis.minY, vis.midY - height / 2), width: size.width, height: height)
        } else {
            frame = placement(size: size)
        }
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }

    /// 단축키를 누른 곳이 있는 화면.
    private var anchorScreen: NSScreen {
        NSScreen.screens.first { $0.frame.contains(anchor.mouse) } ?? NSScreen.main ?? NSScreen.screens[0]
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
