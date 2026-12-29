import AppKit

/// Opens beside a problem or a footnote's number that the pointer rests on, and stays while the pointer is on either.
final class CiteBox {
    private unowned let owner: CiteCoordinator
    private(set) var panel: PopupPanel?
    private var place: Int?, timer: Timer?, spot = NSRect.zero

    init(_ owner: CiteCoordinator) { self.owner = owner }

    func rest(on new: Int) {
        guard OpenMenu.current == nil, NSEvent.pressedMouseButtons == 0 else { return }
        let (footnote, issues) = owner.about(new)
        guard footnote != nil || !issues.isEmpty else { return leave() }
        guard panel == nil || !spot.contains(NSEvent.mouseLocation) else { return }
        guard new != place else { return }
        place = new
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in self?.open(at: new) }
    }

    /// The pointer is on something else. It has a moment to get to the box.
    func leave() {
        if panel == nil { timer?.invalidate(); place = nil }
    }

    func close() {
        timer?.invalidate()
        (timer, place) = (nil, nil)
        panel?.hide()
        panel = nil
    }

    func open(at place: Int) {
        let (footnote, issues) = owner.about(place), view = owner.textView
        close()
        guard let window = view.window, let layout = view.layoutManager, let container = view.textContainer, footnote != nil || !issues.isEmpty else { return }
        let glyph = layout.glyphIndexForCharacter(at: place)
        let box = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).offsetBy(dx: view.textContainerOrigin.x, dy: view.textContainerOrigin.y)
        spot = window.convertToScreen(view.convert(box, to: nil))
        let content = CiteBoxView(owner, footnote, issues), new = PopupPanel(content)
        new.appearance = window.appearance
        new.show(OpenMenu.frame(content.frame.size, beside: spot, isInner: false, on: (window.screen ?? .main)?.visibleFrame), over: window)
        (panel, self.place) = (new, place)
        // Opened from the list, the pointer need not be near it. It closes once the pointer has been there and left.
        var wasThere = false, away = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self, let panel = self.panel, NSApp.isActive, view.window?.isVisible == true, !view.isHiddenOrHasHiddenAncestor else { self?.close(); return }
            let isThere = self.spot.union(panel.frame).insetBy(dx: -6, dy: -6).contains(NSEvent.mouseLocation)
            wasThere = wasThere || isThere
            away = isThere ? 0 : away + 1
            if wasThere, away >= 3 { self.close() }
        }
        NSAccessibility.post(element: view, notification: .announcementRequested, userInfo: [.announcement: content.spoken, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }
}

/// What the box says: a footnote's text, then each problem with what can be done about it.
final class CiteBoxView: NSView {
    private static let width: CGFloat = 380, pad: CGFloat = 12, longest = 400
    private(set) var spoken = ""
    private(set) var buttons: [PlannerButton] = []
    private var lines: [CGFloat] = [], dots: [(CGFloat, NSColor)] = []

    init(_ owner: CiteCoordinator, _ footnote: Footnotes.Footnote?, _ issues: [CiteIssue]) {
        super.init(frame: .zero)
        var y = Self.pad
        func add(_ part: PlannerPart, after gap: CGFloat = 0, x: CGFloat = Self.pad) {
            let width = Self.width - x - Self.pad, height = part.fit(width)
            part.frame = NSRect(x: x, y: y + gap, width: width, height: height)
            addSubview(part)
            y += gap + height
        }
        func row(_ row: [PlannerButton]) {
            for button in row { button.pad = 10 }
            buttons += row
            // Side by side if they fit, or else one under another.
            let isOneRow = row.map(\.width).reduce(0, +) + 6 <= Self.width - 2 * Self.pad
            for line in isOneRow ? [row] : row.map({ [$0] }) { add(PlannerRow(line.map { ($0, min($0.width, Self.width - 2 * Self.pad)) } + [(NSView(), nil)], height: 26), after: 7) }
        }
        if let footnote {
            let text = footnote.text.trimmed.replacingOccurrences(of: "*", with: "")
            add(PlannerText("Footnote \(footnote.number)", size: 12, .semibold))
            add(PlannerText(text.isEmpty ? "Nothing is written in it yet." : text.count > Self.longest ? text.prefix(Self.longest) + "…" : text, size: 13, .regular, text.isEmpty ? .secondary : .text), after: 3)
            row([PlannerButton("edit", "Edit Footnote") { [weak owner] in owner?.edit(footnote) }])
            spoken = "Footnote \(footnote.number). \(text)"
        }
        for issue in issues {
            if y > Self.pad { y += Self.pad; lines.append(y); y += Self.pad }
            dots.append((y + 8, CiteCoordinator.color(issue.severity)))
            add(PlannerText(issue.severity.title + (issue.ref.map { "  ·  AGLC4 \($0)" } ?? ""), size: 11, .semibold, .secondary), x: Self.pad + 14)
            add(PlannerText(issue.message, size: 13), after: 3)
            let fix = issue.fix.map { _ in PlannerButton("fix", issue.fixTitle(in: owner.textView.string), .prominent) { [weak owner] in owner?.fix(issue) } }
            row([fix, PlannerButton("ignore", "Ignore This Rule", tip: "Stop looking for “\(issue.rule)” in every note. Settings › Citations has the list.") { [weak owner] in owner?.ignore(issue.rule) }].compactMap { $0 })
            spoken += " \(issue.severity.title). \(issue.message)"
        }
        frame.size = NSSize(width: Self.width, height: y + Self.pad)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        theme.color(.hairline).setFill()
        for y in lines { NSRect(x: 0, y: y, width: bounds.width, height: 1).fill() }
        for (y, color) in dots {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: Self.pad, y: y - 4, width: 8, height: 8)).fill()
        }
    }
}
