import AppKit

/// A database as a kanban board: a column for each value of the property it is grouped by, and a card for each note.
/// It has the keyboard for all of its cards.
final class BoardView: NSView {
    struct Place: Equatable { var column = 0, card = 0 }
    static let mostColumns = 200, mostCards = 2000
    private static let gap: CGFloat = 12

    unowned let owner: DatabaseController
    let scroll = InnerScrollView()
    private(set) var groups: [DatabaseResult.Group] = []
    private(set) var columns: [BoardColumn] = []
    var place = Place() { didSet { mark() } }
    /// A card that is moving, and the column it is going to, to follow it there.
    var following: (path: String, key: String)?
    let carried = PlannerCarried()
    /// While a column has a scroll that may come back here.
    var isPassingOn = false
    private lazy var choose = PlannerButton("board:group", "Choose a property", symbol: "square.stack") { [weak self] in self?.chooseGroup() }
    /// What is said in place of cards, or after them.
    private var note = ""

    init(_ owner: DatabaseController) {
        self.owner = owner
        super.init(frame: .zero)
        scroll.documentView = self
        scroll.hasHorizontalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.drawsBackground = false
        addSubview(choose)
        setAccessibilityElement(true)
        setAccessibilityRole(.list)
        setAccessibilityLabel("Notes in this database, on a board")
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { owner.closePanel(); DispatchQueue.main.async { self.mark() }; return true }
    override func resignFirstResponder() -> Bool { DispatchQueue.main.async { self.mark() }; return true }

    var card: BoardCard? { columns.indices.contains(place.column) && columns[place.column].cards.cards.indices.contains(place.card) ? columns[place.column].cards.cards[place.card] : nil }

    private func chooseGroup() { owner.groupMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: choose.bounds.maxY + 2), in: choose) }

    // MARK: What is shown

    /// Keeps to the same note, in the same column if it is still there.
    func show(_ new: [DatabaseResult.Group], _ fields: [(id: String, title: String)], lines: Int?, value: (DataRow, String) -> DataValue) {
        let path = following?.path ?? card?.row.path, key = following?.key ?? (groups.indices.contains(place.column) ? groups[place.column].key : nil), theme = Theme.current
        groups = Array(new.prefix(Self.mostColumns))
        while columns.count < groups.count {
            columns.append(BoardColumn())
            addSubview(columns.last!)
        }
        while columns.count > groups.count { columns.removeLast().removeFromSuperview() }
        var left = Self.mostCards
        for (column, group) in zip(columns, groups) {
            var cards: [BoardCard] = []
            for row in group.rows.prefix(left) {
                cards.append(BoardCard(row, fields, at: cards.last.map { $0.frame.maxY + 8 } ?? 0, width: BoardColumn.width - 2 * BoardColumn.pad, lines: lines, value: value, theme))
            }
            left -= cards.count
            column.show(owner.columnName(group), cards, total: group.rows.count, isNone: group.value.isEmpty)
        }
        note = new.isEmpty ? "A board has a column for each value of a property." : new.count > Self.mostColumns || left == 0 ? "There are more than a board can show. Filter to see the rest." : ""
        choose.isHidden = !new.isEmpty
        following = nil
        fit()
        let same = path.flatMap { path in find(path, in: key) }
        place = same ?? clamped(place)
    }

    private func find(_ path: String, in key: String?) -> Place? {
        let all = columns.indices.compactMap { c in columns[c].cards.cards.firstIndex { $0.row.path == path }.map { Place(column: c, card: $0) } }
        return all.first { groups[$0.column].key == key } ?? all.first
    }

    /// The nearest there is, for a card that has gone.
    private func clamped(_ place: Place) -> Place {
        func has(_ column: Int) -> Bool { columns.indices.contains(column) && !columns[column].cards.cards.isEmpty }
        guard let column = has(place.column) ? place.column : columns.indices.filter(has).min(by: { abs($0 - place.column) < abs($1 - place.column) }) else { return Place() }
        return Place(column: column, card: min(place.card, columns[column].cards.cards.count - 1))
    }

    /// The least height that shows every card.
    var tall: CGFloat { max(110, 2 * Self.gap + (columns.map(\.tall).max() ?? 0)) }

    func fit() {
        let room = scroll.contentSize, wide = Self.gap + CGFloat(columns.count) * (BoardColumn.width + Self.gap)
        setFrameSize(NSSize(width: max(room.width, wide + (note.isEmpty || columns.isEmpty ? 0 : 200)), height: room.height))
        for (n, column) in columns.enumerated() {
            let height = column.fit(max(60, room.height - 2 * Self.gap))
            column.frame = NSRect(x: Self.gap + CGFloat(n) * (BoardColumn.width + Self.gap), y: Self.gap, width: BoardColumn.width, height: height)
        }
        choose.frame = NSRect(x: Self.gap, y: 40, width: choose.width, height: 26)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        theme.color(.background).setFill()
        dirtyRect.fill()
        guard !note.isEmpty else { return }
        PlannerLook.text(note, PlannerLook.font(13), theme.color(.secondary), wraps: true).draw(in: NSRect(x: (columns.last?.frame.maxX ?? 0) + Self.gap, y: 14, width: columns.isEmpty ? 500 : 180, height: 80))
    }

    /// Shows which card has the keyboard.
    private func mark() {
        let hasKeyboard = window?.firstResponder === self
        for (n, column) in columns.enumerated() { column.cards.chosen = hasKeyboard && n == place.column ? place.card : nil }
        setAccessibilityValue(card.map { "\($0.words), in \(owner.columnName(groups[place.column]))" })
        if hasKeyboard { NSAccessibility.post(element: self, notification: .valueChanged) }
    }

    func go(to new: Place) {
        place = clamped(new)
        guard let card else { return }
        let column = columns[place.column]
        scrollToVisible(column.frame.insetBy(dx: -Self.gap, dy: 0))
        column.cards.scrollToVisible(card.frame.insetBy(dx: 0, dy: -4))
        owner.reveal(convert(card.frame, from: column.cards), in: self)
    }

    /// Goes to a note. False if it is not on the board.
    func go(to path: String) -> Bool {
        guard let place = find(path, in: nil) else { return false }
        go(to: place)
        return true
    }

    // MARK: Moving cards

    /// The next column that way, for the card the keyboard is on.
    func carry(_ step: Int) {
        guard groups.indices.contains(place.column + step) else { return }
        move(place, to: place.column + step)
    }

    func move(_ from: Place, to column: Int) {
        guard from.column != column, groups.indices.contains(column), let row = columns[from.column].cards.cards.indices.contains(from.card) ? columns[from.column].cards.cards[from.card].row : nil else { return }
        guard owner.canMoveCards else { NSSound.beep(); return owner.say("Notes can't be moved between these columns") }
        following = (row.path, groups[column].key)
        owner.move(row, from: groups[from.column].value, to: groups[column].value)
        // It may not show any more.
        following = nil
        go(to: place)
    }
}
