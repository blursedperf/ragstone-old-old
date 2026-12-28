import AppKit

/// Words, which can wrap, with a symbol before them if there is one.
final class PlannerText: NSView, PlannerPart {
    private let text: (words: String, font: NSFont, color: ThemeColor)
    private let symbol: String?
    private let isRight: Bool

    init(_ words: String, size: CGFloat = 12, _ weight: NSFont.Weight = .regular, _ color: ThemeColor = .text, symbol: String? = nil, right: Bool = false) {
        text = (words, PlannerLook.font(size, weight), color)
        (self.symbol, isRight) = (symbol, right)
        super.init(frame: .zero)
        setAccessibilityElement(!words.isEmpty)
        setAccessibilityRole(.staticText)
        setAccessibilityValue(words)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    private var words: NSAttributedString { PlannerLook.text(text.words, text.font, theme.color(text.color), wraps: true) }
    var width: CGFloat { words.size().width.rounded(.up) + (symbol == nil ? 0 : 20) + 1 }
    private var x: CGFloat { symbol == nil ? 0 : 20 }

    private func height(_ width: CGFloat) -> CGFloat {
        words.boundingRect(with: NSSize(width: max(20, width - x), height: 1_000), options: .usesLineFragmentOrigin).height.rounded(.up)
    }

    func fit(_ width: CGFloat) -> CGFloat { height(width) + 2 }

    override func draw(_ dirtyRect: NSRect) {
        let height = min(height(bounds.width), bounds.height), y = ((bounds.height - height) / 2).rounded()
        if let symbol { PlannerLook.draw(symbol: symbol, in: NSRect(x: 0, y: 0, width: 14, height: bounds.height), size: 12, theme.color(.secondary)) }
        let words = words
        let left = isRight ? max(0, bounds.width - words.size().width) : x
        words.draw(with: NSRect(x: left, y: y, width: bounds.width - left, height: height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}

/// Things side by side. Those with no width share what is left.
final class PlannerRow: NSView, PlannerPart {
    private let parts: [(view: NSView, width: CGFloat?)]
    private let height: CGFloat

    init(_ parts: [(NSView, CGFloat?)], height: CGFloat = 24) {
        (self.parts, self.height) = (parts, height)
        super.init(frame: .zero)
        for part in parts { addSubview(part.0) }
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    func fit(_ width: CGFloat) -> CGFloat {
        let gap: CGFloat = 6, fixed = parts.compactMap(\.width).reduce(0, +) + gap * CGFloat(parts.count - 1)
        let share = max(0, width - fixed) / CGFloat(max(1, parts.filter { $0.width == nil }.count))
        var x: CGFloat = 0
        for part in parts {
            part.view.frame = NSRect(x: x, y: 0, width: part.width ?? share, height: height)
            x += (part.width ?? share) + gap
        }
        return height
    }
}

/// How much of the day is done.
final class PlannerProgress: NSView, PlannerPart {
    private let part: CGFloat
    init(_ done: Int, of total: Int) {
        part = CGFloat(done) / CGFloat(max(1, total))
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }
    func fit(_ width: CGFloat) -> CGFloat { 4 }

    override func draw(_ dirtyRect: NSRect) {
        for (width, color) in [(bounds.width, Theme.current.blend(.text, 0.1, into: .background)), (bounds.width * part, Theme.current.color(.accent))] where width > 0 {
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: width, height: 4), xRadius: 2, yRadius: 2).fill()
        }
    }
}

/// What is written under Notes in a day's note, as it looks there. It is changed in the note itself.
final class PlannerNotes: NSView, PlannerPart {
    private static let most = 6_000
    private let text = EditorTextView.make()
    private let renderer: NoteRenderer

    init(_ notes: String) {
        renderer = NoteRenderer(text)
        super.init(frame: .zero)
        text.margin = 0
        text.autoresizingMask = []
        text.string = notes.count > Self.most ? notes.prefix(Self.most) + "…" : notes
        text.isEditable = false
        text.isSelectable = false
        text.apply(.current)
        addSubview(text)
        renderer.load(note: nil, finder: nil)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func fit(_ width: CGFloat) -> CGFloat {
        text.setFrameSize(NSSize(width: width, height: 10))
        guard let layout = text.layoutManager, let container = text.textContainer else { return 0 }
        layout.ensureLayout(for: container)
        let height = layout.usedRect(for: container).height.rounded(.up)
        text.setFrameSize(NSSize(width: width, height: height))
        return height
    }
}

/// A bordered box of parts, one under another.
final class PlannerCard: NSView, PlannerPart {
    private let parts: [PlannerPart]
    /// Stays at the bottom if there is room to spare.
    private let foot: PlannerPart?
    private let pad: CGFloat
    /// Drawn in the accent colour, for today.
    var isMarked = false
    var isQuiet = false
    /// Something dragged would go here.
    var isTarget = false { didSet { if isTarget != oldValue { needsDisplay = true } } }

    init(_ parts: [PlannerPart], foot: PlannerPart? = nil, pad: CGFloat = 12) {
        (self.parts, self.foot, self.pad) = (parts, foot, pad)
        super.init(frame: .zero)
        for part in parts + [foot].compactMap({ $0 }) { addSubview(part) }
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    func fit(_ width: CGFloat) -> CGFloat { fit(width, least: 0) }

    func fit(_ width: CGFloat, least: CGFloat) -> CGFloat {
        let inner = width - 2 * pad, gap: CGFloat = 7
        var y = pad
        for part in parts {
            let height = part.fit(inner)
            part.frame = NSRect(x: pad, y: y, width: inner, height: height)
            y += height + gap
        }
        guard let foot else { return max(least, y - gap + pad) }
        let height = foot.fit(inner), total = max(least, y + height + pad)
        foot.frame = NSRect(x: pad, y: total - pad - height, width: inner, height: height)
        return total
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
        (isTarget ? theme.blend(.accent, 0.08, into: .background) : isQuiet ? theme.blend(.chrome, 0.25, into: .background) : theme.color(.background)).setFill()
        shape.fill()
        theme.color(isMarked || isTarget ? .accent : .line).setStroke()
        shape.stroke()
    }
}
