import AppKit
import TabSpellCore

/// 입력창 바로 아래에 뜨는 작은 패널. 포커스를 가져가지 않습니다(입력창은 그대로).
final class Panel {
    private let panel: NSPanel
    private let modeLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let spinner = NSProgressIndicator()
    private let textView = NSTextView()
    private let scroll = NSScrollView()
    private let hintLabel = NSTextField(labelWithString: "")
    private let width: CGFloat = 440
    private var anchor: (field: CGRect?, caret: CGRect?, mouse: CGPoint) = (nil, nil, .zero)

    var isVisible: Bool { panel.isVisible }
    var frame: NSRect { panel.frame }

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 120),
                        styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let bg = NSVisualEffectView()
        bg.material = .popover
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 10
        bg.layer?.masksToBounds = true
        bg.layer?.borderWidth = 1
        bg.layer?.borderColor = NSColor.separatorColor.cgColor
        panel.contentView = bg

        modeLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        modeLabel.textColor = .white
        modeLabel.wantsLayer = true
        modeLabel.layer?.cornerRadius = 4
        modeLabel.alignment = .center
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = .tertiaryLabelColor

        textView.isEditable = false
        textView.isSelectable = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 0, height: 2)
        textView.textContainer?.lineFragmentPadding = 0
        textView.isVerticallyResizable = true
        textView.textContainer?.widthTracksTextView = true
        scroll.documentView = textView
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        for v in [modeLabel, statusLabel, spinner, scroll, hintLabel] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            bg.addSubview(v)
        }
        NSLayoutConstraint.activate([
            modeLabel.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 12),
            modeLabel.topAnchor.constraint(equalTo: bg.topAnchor, constant: 10),
            modeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 54),
            modeLabel.heightAnchor.constraint(equalToConstant: 18),
            spinner.leadingAnchor.constraint(equalTo: modeLabel.trailingAnchor, constant: 8),
            spinner.centerYAnchor.constraint(equalTo: modeLabel.centerYAnchor),
            statusLabel.leadingAnchor.constraint(equalTo: spinner.trailingAnchor, constant: 4),
            statusLabel.centerYAnchor.constraint(equalTo: modeLabel.centerYAnchor),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: bg.trailingAnchor, constant: -12),
            scroll.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: modeLabel.bottomAnchor, constant: 8),
            hintLabel.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 12),
            hintLabel.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 6),
            hintLabel.bottomAnchor.constraint(equalTo: bg.bottomAnchor, constant: -8),
        ])
    }

    func setAnchor(field: CGRect?, caret: CGRect?) {
        anchor = (field, caret, NSEvent.mouseLocation)
    }

    // MARK: 상태별 표시

    func showLoading(_ mode: Mode, hotKey: String) {
        setMode(mode)
        spinner.startAnimation(nil)
        statusLabel.stringValue = mode == .correct ? "맞춤법 확인 중…" : "AI로 다듬는 중…"
        statusLabel.textColor = .secondaryLabelColor
        setBody(nil)
        hintLabel.stringValue = "Esc 닫기"
        present()
    }

    func showResult(_ mode: Mode, source: String, result: String, hotKey: String, otherReady: Bool) {
        setMode(mode)
        spinner.stopAnimation(nil)
        let ops = Diff.compute(source, result)
        let changes = Diff.changeCount(ops)
        let switchHint = "\(hotKey) \(mode.other.label)" + (otherReady ? "" : " 보기")
        if changes == 0 {
            statusLabel.stringValue = mode == .correct ? "고칠 곳 없음" : "다듬을 곳 없음"
            statusLabel.textColor = .systemGreen
            setBody(nil)
            hintLabel.stringValue = "Esc 닫기 · \(switchHint)"
        } else {
            statusLabel.stringValue = mode == .correct ? "\(changes)곳 고침" : "다듬은 글"
            statusLabel.textColor = .secondaryLabelColor
            setBody(render(ops, showDeletions: mode == .correct))
            hintLabel.stringValue = "Tab 적용 · Esc 닫기 · \(switchHint)"
        }
        present()
    }

    func showMessage(_ text: String, isError: Bool, mode: Mode? = nil) {
        if let mode { setMode(mode) } else {
            modeLabel.stringValue = "tab-spell"
            modeLabel.layer?.backgroundColor = NSColor.systemGray.cgColor
        }
        spinner.stopAnimation(nil)
        statusLabel.stringValue = ""
        let attr = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 13),
            .foregroundColor: isError ? NSColor.systemRed : NSColor.labelColor,
        ])
        setBody(attr)
        hintLabel.stringValue = "Esc 닫기"
        present()
    }

    func hide() {
        spinner.stopAnimation(nil)
        panel.orderOut(nil)
    }

    // MARK: 내부

    private func setMode(_ mode: Mode) {
        modeLabel.stringValue = " \(mode.label) "
        modeLabel.layer?.backgroundColor = (mode == .correct ? NSColor.systemGreen : NSColor.systemPurple).cgColor
    }

    private func setBody(_ attr: NSAttributedString?) {
        textView.textStorage?.setAttributedString(attr ?? NSAttributedString())
        scroll.isHidden = attr == nil
    }

    private func render(_ ops: [DiffOp], showDeletions: Bool) -> NSAttributedString {
        let font = NSFont.systemFont(ofSize: 14)
        let base: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
        let out = NSMutableAttributedString()
        for op in ops {
            switch op {
            case .equal(let s):
                out.append(NSAttributedString(string: s, attributes: base))
            case .insert(let s):
                var a = base
                a[.backgroundColor] = NSColor.systemGreen.withAlphaComponent(0.28)
                out.append(NSAttributedString(string: s, attributes: a))
            case .delete(let s):
                guard showDeletions else { continue }
                if s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    // 지운 띄어쓰기는 빨간 세로 막대로
                    out.append(NSAttributedString(string: "|", attributes: [
                        .font: NSFont.systemFont(ofSize: 13, weight: .bold), .foregroundColor: NSColor.systemRed,
                    ]))
                } else {
                    out.append(NSAttributedString(string: s, attributes: [
                        .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.systemRed,
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    ]))
                }
            }
        }
        return out
    }

    private func present() {
        // 본문 높이를 재서 패널 크기를 정합니다 (최대 260pt, 넘치면 스크롤).
        textView.frame.size.width = width - 24
        var bodyHeight: CGFloat = 0
        if !scroll.isHidden, let lm = textView.layoutManager, let tc = textView.textContainer {
            tc.containerSize = NSSize(width: width - 24, height: .greatestFiniteMagnitude)
            lm.ensureLayout(for: tc)
            bodyHeight = min(ceil(lm.usedRect(for: tc).height) + 6, 260)
        }
        scroll.constraints.filter { $0.firstAttribute == .height }.forEach { scroll.removeConstraint($0) }
        scroll.heightAnchor.constraint(equalToConstant: bodyHeight).isActive = true
        let height = 10 + 18 + 8 + bodyHeight + 6 + 14 + 8
        panel.setFrame(placement(size: NSSize(width: width, height: height)), display: true)
        panel.orderFrontRegardless()
    }

    /// 입력창 바로 아래. 화면 밖으로 나가면 커서 줄 아래, 그래도 안 되면 위쪽에 둡니다.
    private func placement(size: NSSize) -> NSRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        func cocoa(_ r: CGRect) -> NSRect { NSRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height) }
        let gap: CGFloat = 6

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
        // 1순위: 아래쪽에 들어가는 첫 후보
        for target in candidates {
            let vis = visible(for: target)
            let below = target.minY - gap - size.height
            if below >= vis.minY { return NSRect(x: clampX(target, vis), y: below, width: size.width, height: size.height) }
        }
        // 2순위: 커서(없으면 입력창) 위쪽
        let target = candidates.first!
        let vis = visible(for: target)
        let above = min(target.maxY + gap, vis.maxY - size.height)
        return NSRect(x: clampX(target, vis), y: max(above, vis.minY), width: size.width, height: size.height)
    }
}
