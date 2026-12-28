import AppKit

/// A table drawn over the room its lines leave in a note. One cell can be typed in, or a block of them chosen.
final class TableView: NSView {
    typealias Cell = MarkdownTable.Cell
    /// Where the caret goes in a cell.
    enum Place {
        case start, end, at(Int)
        /// On the first or last line, below or above a place on the screen.
        case across(CGFloat, top: Bool)
        /// Nearest to a point in this view.
        case point(NSPoint)
    }
    /// The handle of a row or column, or a button that adds one.
    enum Part: Equatable { case row(Int), column(Int), addRow, addColumn }

    /// Room round the table for its handles, over the text's margins.
    static let gutter = NSEdgeInsets(top: 10, left: 18, bottom: 18, right: 20)

    unowned let tables: TableCoordinator
    unowned let item: TableCoordinator.Item
    var table: MarkdownTable { item.found.table }
    var note: EditorTextView? { tables.textView }
    var editor: CellEditor { tables.editor }

    private(set) var editing: Cell?
    var block: TableBlock? { didSet { if block != oldValue { needsDisplay = true } } }
    /// How far a table wider than the note is scrolled.
    var offset: CGFloat = 0 { didSet { if offset != oldValue { placeEditor(); needsDisplay = true } } }
    var hovered: Cell? { didSet { if hovered != oldValue { needsDisplay = true } } }
    /// What is being dragged, and the line where it would go.
    var moving: (part: Part, line: CGFloat?)? { didSet { needsDisplay = true } }

    init(_ item: TableCoordinator.Item, _ tables: TableCoordinator) {
        (self.item, self.tables) = (item, tables)
        super.init(frame: .zero)
        clipsToBounds = true
        registerForDraggedTypes([.string, .fileURL])
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override var acceptsFirstResponder: Bool { block != nil }

    // MARK: Places

    /// The part of the table that shows, in this view.
    var grid: NSRect {
        NSRect(x: Self.gutter.left, y: Self.gutter.top, width: min(item.layout.width, item.layout.available), height: item.layout.height)
    }

    var mostOffset: CGFloat { max(0, item.layout.width - item.layout.available) }

    func inTable(_ point: NSPoint) -> NSPoint { NSPoint(x: point.x - Self.gutter.left + offset, y: point.y - Self.gutter.top) }
    func box(_ rect: NSRect) -> NSRect { rect.offsetBy(dx: Self.gutter.left - offset, dy: Self.gutter.top) }

    private func inner(_ cell: Cell) -> NSRect { box(item.layout.frame(cell)).insetBy(dx: TableLayout.padding.width, dy: TableLayout.padding.height) }

    /// The table was changed, or is a different size.
    func refresh() {
        block = block.map { TableBlock(table.fitted($0.from), table.fitted($0.to)) }
        if let editing, table.fitted(editing) != editing { self.editing = table.fitted(editing) }
        if let editing, MarkdownTable.written(editor.string) != table[editing] {
            let caret = editor.selectedRange().location
            editor.fill(MarkdownTable.typed(table[editing]))
            editor.setSelectedRange(NSRange(location: min(caret, editor.string.utf16.count), length: 0))
        }
        offset = min(offset, mostOffset)
        setAccessibilityLabel("Table, \(table.rows.count) rows, \(table.header.count) columns")
        placeEditor()
        needsDisplay = true
    }

    func placeEditor() {
        guard editor.superview === self else { return }
        // The caret has a view of its own, which would show outside an editor with no size.
        editor.clipsToBounds = editing == nil
        editor.insertionPointColor = editing == nil ? .clear : Theme.current.color(.text)
        guard let editing else { return editor.frame = .zero }
        let frame = inner(editing)
        if editor.frame != frame { editor.frame = frame }
        editor.style(item.layout.text(editing).string)
    }

    /// What is typed in the cell that has the keyboard.
    var typing: (cell: Cell, text: String)? { editing.map { ($0, editor.string) } }

    /// Scrolls a wide table, and the note, to show a cell.
    func reveal(_ cell: Cell) {
        let frame = item.layout.frame(cell)
        if frame.minX < offset { offset = frame.minX } else if frame.maxX > offset + item.layout.available { offset = min(frame.minX, frame.maxX - item.layout.available) }
        scrollToVisible(box(frame).insetBy(dx: 0, dy: -8))
    }

    // MARK: Typing in a cell

    func edit(_ cell: Cell, _ place: Place) {
        let cell = table.fitted(cell)
        block = nil
        if editor.superview !== self {
            editor.table?.editorEnded()
            addSubview(editor)
            editor.table = self
        }
        if editing != cell || window?.firstResponder !== editor {
            tables.endRun()
            editor.fill(MarkdownTable.typed(table[cell]))
            editing = cell
            editor.setAccessibilityLabel(cell.row < 0 ? "Heading of column \(cell.column + 1)" : "Row \(cell.row + 1), column \(cell.column + 1)")
            tables.resize(item)
        }
        if window?.firstResponder !== editor { window?.makeFirstResponder(editor) }
        put(place)
        tables.keepPlace(item, cell)
        reveal(cell)
    }

    private func put(_ place: Place) {
        let length = editor.string.utf16.count
        let caret: Int = switch place {
        case .start: 0
        case .end: length
        case .at(let n): min(max(n, 0), length)
        case .across(let x, let top):
            editor.characterIndexForInsertion(at: NSPoint(x: editor.convert(window?.convertPoint(fromScreen: NSPoint(x: x, y: 0)) ?? .zero, from: nil).x, y: top ? 4 : editor.bounds.maxY - 4))
        case .point(let point): editor.characterIndexForInsertion(at: convert(point, to: editor))
        }
        editor.setSelectedRange(NSRange(location: caret, length: 0))
    }

    /// The keyboard came back to the cell it was last in.
    func editorBegan() {
        guard editing == nil else { return }
        guard let cell = tables.lastCell(in: item) else { return }
        editor.fill(MarkdownTable.typed(table[cell]))
        editing = cell
        tables.resize(item)
    }

    func editorEnded() {
        guard editing != nil else { return }
        editing = nil
        tables.endRun()
        tables.cellCompleter.close()
        tables.resize(item)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, layout = item.layout, grid = grid, line = theme.color(.line)
        NSGraphicsContext.saveGraphicsState()
        NSRect(x: grid.minX, y: grid.minY, width: grid.width + 1, height: grid.height + 1).clip()
        for r in -1..<table.rows.count {
            for c in table.header.indices {
                let cell = Cell(row: r, column: c), frame = box(layout.frame(cell))
                guard frame.intersects(dirtyRect), frame.maxX > grid.minX, frame.minX < grid.maxX else { continue }
                let isMoving = switch moving?.part { case .row(let n): n == r; case .column(let n): n == c; default: false }
                if isMoving { theme.blend(.accent, 0.1, into: .background).setFill(); frame.fill() }
                if block?.contains(cell) == true { theme.color(.selection).setFill(); frame.fill() }
                guard cell != editing else { continue }
                CellStack(layout.text(cell).string, width: inner(cell).width).draw(at: inner(cell).origin)
            }
        }
        line.setFill()
        for y in layout.rows { NSRect(x: grid.minX, y: grid.minY + y, width: grid.width + 1, height: 1).fill(using: .sourceOver) }
        for x in layout.columns { NSRect(x: grid.minX + x - offset, y: grid.minY, width: 1, height: grid.height + 1).fill(using: .sourceOver) }
        // A firmer line under the headings.
        theme.color(.marks).setFill()
        NSRect(x: grid.minX, y: grid.minY + layout.rows[1] - 0.5, width: grid.width + 1, height: 1.5).fill(using: .sourceOver)
        if let block {
            theme.color(.accent).setStroke()
            let edge = NSBezierPath(rect: box(layout.frame(block)).insetBy(dx: 0.5, dy: 0.5))
            edge.lineWidth = 1.5
            edge.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
        drawEdges(theme, grid)
        drawParts(theme)
    }

    /// Shows that a wide table goes on past where it is cut off.
    private func drawEdges(_ theme: Theme, _ grid: NSRect) {
        let background = theme.color(.background)
        if offset > 1 { NSGradient(starting: background, ending: background.withAlphaComponent(0))?.draw(in: NSRect(x: grid.minX, y: grid.minY, width: 22, height: grid.height + 1), angle: 0) }
        if offset < mostOffset - 1 { NSGradient(starting: background.withAlphaComponent(0), ending: background)?.draw(in: NSRect(x: grid.maxX - 21, y: grid.minY, width: 22, height: grid.height + 1), angle: 0) }
    }
}
