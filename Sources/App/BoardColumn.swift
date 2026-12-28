import AppKit

/// One column of a board: its value and how many notes have it, over cards that scroll.
final class BoardColumn: NSView {
    static let width: CGFloat = 256, head: CGFloat = 34, pad: CGFloat = 8
    let cards = BoardCards(), scroll = InnerScrollView()
    private var title = NSAttributedString(), count = NSAttributedString()
    var isTarget = false { didSet { if isTarget != oldValue { needsDisplay = true } } }

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        scroll.documentView = cards
        scroll.goesAcross = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    func show(_ title: String, _ all: [BoardCard], total: Int, isNone: Bool) {
        let theme = Theme.current
        self.title = PlannerLook.text(title, PlannerLook.font(13, .semibold), theme.color(isNone ? .secondary : .heading))
        count = PlannerLook.text(String(total), PlannerLook.font(11), theme.color(.secondary))
        cards.cards = all
        cards.needsDisplay = true
        needsDisplay = true
    }

    private var inside: CGFloat { (cards.cards.last?.frame.maxY ?? 40) + 2 }
    var tall: CGFloat { Self.head + inside + Self.pad }

    /// As high as its cards, up to the room there is.
    func fit(_ room: CGFloat) -> CGFloat {
        cards.setFrameSize(NSSize(width: Self.width - 2 * Self.pad, height: inside))
        let height = min(room, tall)
        scroll.frame = NSRect(x: Self.pad, y: Self.head, width: Self.width - 2 * Self.pad, height: max(0, height - Self.head - Self.pad))
        return height
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8)
        (isTarget ? theme.blend(.accent, 0.14, into: .background) : theme.blend(.text, 0.05, into: .background)).setFill()
        shape.fill()
        if isTarget {
            shape.lineWidth = 2
            theme.color(.accent).setStroke()
            shape.stroke()
        }
        let wide = min(title.size().width + 1, bounds.width - 60)
        title.draw(in: NSRect(x: 14, y: 9, width: wide, height: 18))
        count.draw(at: NSPoint(x: 14 + wide + 8, y: 11))
    }
}

/// A column's cards, drawn as they come into view.
final class BoardCards: NSView {
    var cards: [BoardCard] = []
    var chosen: Int? { didSet { if chosen != oldValue { needsDisplay = true } } }
    var carried: Int? { didSet { if carried != oldValue { needsDisplay = true } } }
    override var isFlipped: Bool { true }

    func card(at point: NSPoint) -> Int? { cards.firstIndex { $0.frame.contains(point) } }

    override func draw(_ dirtyRect: NSRect) {
        for (n, card) in cards.enumerated() where card.frame.intersects(dirtyRect) { card.draw(isChosen: n == chosen, isCarried: n == carried, .current) }
    }
}

/// Scrolls within something else that scrolls. What it can't do itself it leaves to that.
final class InnerScrollView: NSScrollView {
    /// In a note, or on a board.
    var goesAcross = true, isInNote = false
    private var isPassing = false

    override func scrollWheel(with event: NSEvent) {
        // A swipe keeps to the way it began, even as it slows down.
        if event.phase == .began || (event.phase.isEmpty && event.momentumPhase.isEmpty) {
            let isAcross = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
            isPassing = isAcross ? !goesAcross : isInNote && !hasMore(up: event.scrollingDeltaY > 0)
        }
        if isPassing { nextResponder?.scrollWheel(with: event) } else { super.scrollWheel(with: event) }
    }

    func hasMore(up: Bool) -> Bool {
        let shown = contentView.bounds
        return up ? shown.minY > 0.5 : shown.maxY < (documentView?.frame.height ?? 0) - 0.5
    }
}
