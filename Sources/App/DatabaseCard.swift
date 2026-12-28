import AppKit

/// What a database needs of the note that it is in.
protocol DatabasePlace: AnyObject {
    /// What a block says now, and a way to change it.
    var text: String { get }
    func write(_ text: String)
    /// It may now need more room, or less.
    func fit()
    /// The keyboard goes on to the text.
    func leave(after: Bool)
}

/// The frame round a database in a note. Keys that nothing in it takes stop here, or they would be typed in the note.
final class DatabaseCard: NSView {
    static let most: CGFloat = 460

    init(_ database: DatabaseController) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        database.grid.scroll.isInNote = true
        database.board.scroll.isInNote = true
        addSubview(database.view)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.borderColor = Theme.current.color(.line).cgColor }
    @objc private func themeChanged() { needsDisplay = true }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        subviews.first?.frame = bounds.insetBy(dx: 1, dy: 1)
    }

    override func keyDown(with event: NSEvent) {}
    override func mouseDown(with event: NSEvent) {}
    override func menu(for event: NSEvent) -> NSMenu? { NSMenu() }
}

extension DatabaseController {
    /// How high it would be with every note showing, within reason.
    var height: CGFloat {
        if isUnread { return bar.height + 2 }
        guard result != nil else { return 300 }
        var height = min(DatabaseCard.most, bar.height + (isBoard ? board.tall : max(80, (grid.grid?.size.height ?? 0) + 12)))
        if let panel { height = max(height, panel.frame.maxY + 14) }
        return height + 2
    }

    /// From the text above it to its bar, or from below to its last row.
    func enter(fromBelow: Bool) {
        view.layoutSubtreeIfNeeded()
        let isEmpty = isBoard ? board.card == nil : grid.grid?.lines.isEmpty != false
        guard fromBelow, !isUnread, !isEmpty else {
            focus(bar.button("filter"))
            return reveal(bar.bounds, in: bar)
        }
        view.window?.makeFirstResponder(stop)
        if isBoard { board.go(to: board.place) } else { grid.go(to: .init(line: grid.grid!.lines.count - 1, column: 0)) }
    }

    /// Scrolls the note it is in to show part of it.
    func reveal(_ rect: NSRect, in part: NSView) {
        guard place != nil, let text = view.superview?.superview else { return }
        text.scrollToVisible(text.convert(rect, from: part).insetBy(dx: 0, dy: -6))
    }
}
