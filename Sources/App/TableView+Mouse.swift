import AppKit

/// The mouse in a table: clicking in cells and links, dragging over a block, and the handles that move rows and columns.
extension TableView {
    // MARK: Handles

    private func place(_ part: Part) -> NSRect {
        let grid = grid, layout = item.layout
        switch part {
        case .row(let n): return NSRect(x: grid.minX - 7, y: box(layout.frame(Cell(row: n, column: 0))).midY - 10, width: 13, height: 20)
        case .column(let n):
            let x = min(max(box(layout.frame(Cell(row: -1, column: n))).midX, grid.minX + 10), grid.maxX - 10)
            return NSRect(x: x - 10, y: grid.minY - 7, width: 20, height: 13)
        case .addRow: return NSRect(x: grid.minX, y: grid.maxY + 3, width: grid.width, height: 13)
        case .addColumn: return NSRect(x: grid.maxX + 3, y: grid.minY, width: 13, height: grid.height)
        }
    }

    /// Those that show, which are the ones beside the pointer.
    private var parts: [Part] {
        guard let hovered, moving == nil else { return [] }
        return (hovered.row >= 0 ? [.row(hovered.row)] : []) + [.column(hovered.column), .addRow, .addColumn]
    }

    func part(at point: NSPoint) -> Part? { parts.first { place($0).insetBy(dx: -2, dy: -2).contains(point) } }

    func drawParts(_ theme: Theme) {
        for part in parts + (moving.map { [$0.part] } ?? []) {
            let shape = place(part), path = NSBezierPath(roundedRect: shape.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
            theme.blend(moving == nil ? .chrome : .accent, moving == nil ? 1 : 0.2, into: .background).setFill()
            path.fill()
            theme.color(.line).setStroke()
            path.stroke()
            theme.color(.secondary).setFill()
            switch part {
            case .addRow, .addColumn:
                NSRect(x: shape.midX - 4, y: shape.midY - 0.5, width: 8, height: 1).fill()
                NSRect(x: shape.midX - 0.5, y: shape.midY - 4, width: 1, height: 8).fill()
            case .row, .column:
                let isRow = shape.height > shape.width
                for along in [-4.0, 0, 4] { for across in [-1.5, 1.5] {
                    NSBezierPath(ovalIn: NSRect(x: shape.midX + (isRow ? across : along) - 1, y: shape.midY + (isRow ? along : across) - 1, width: 2, height: 2)).fill()
                } }
            }
        }
        guard let moving, let at = moving.line else { return }
        theme.color(.accent).setFill()
        if case .row = moving.part { NSRect(x: grid.minX, y: Self.gutter.top + at - 1, width: grid.width, height: 3).fill() } else { NSRect(x: Self.gutter.left + at - offset - 1, y: grid.minY, width: 3, height: grid.height).fill() }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        let point = convert(point, from: superview)
        // To the right of a narrow table is still its last column. Round it is the note.
        return grid.contains(point) || part(at: point) != nil || (point.x > grid.maxX && (grid.minY...grid.maxY).contains(point.y)) ? hit : nil
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if grid.contains(point) { hovered = item.layout.cell(at: inTable(point)) }
        let isLink = grid.contains(point) && part(at: point) == nil && link(at: point, command: event.modifierFlags.contains(.command)) != nil
        (part(at: point) != nil ? NSCursor.arrow : isLink ? .pointingHand : .iBeam).set()
    }

    override func mouseExited(with event: NSEvent) { hovered = nil }

    // MARK: Clicking and dragging

    private func hit(_ cell: Cell, _ point: NSPoint) -> (text: CellText, place: Int, character: Int?) {
        let text = item.layout.text(cell), frame = box(item.layout.frame(cell)).insetBy(dx: TableLayout.padding.width, dy: TableLayout.padding.height)
        let hit = CellStack(text.string, width: frame.width).hit(NSPoint(x: point.x - frame.minX, y: point.y - frame.minY))
        return (text, hit.place, hit.character)
    }

    /// The link a click should follow. In the cell being typed in, that takes ⌘.
    func link(at point: NSPoint, command: Bool) -> NoteLink? {
        guard grid.contains(point) else { return nil }
        if item.layout.cell(at: inTable(point)) == editing { return command ? editor.link(at: convert(point, to: editor)) : nil }
        let (text, _, character) = hit(item.layout.cell(at: inTable(point)), point)
        guard let character, let mark = text.string.attribute(.mdLink, at: character, effectiveRange: nil) as? LinkMark else { return nil }
        return mark.needsCommand && !command ? nil : mark.target
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let part = part(at: point) { return press(part, event) }
        if let link = link(at: point, command: event.modifierFlags.contains(.command)) { return tables.textView.onFollow(link) }
        let cell = item.layout.cell(at: inTable(point))
        if event.modifierFlags.contains(.shift), let from = block?.from ?? editing { return choose(TableBlock(from, cell)) }
        editor.isTracking = true
        defer {
            editor.isTracking = false
            placeEditor()
        }
        // Where the click is in what shows, then in what is typed, which has the marks too.
        let (text, place, _) = hit(cell, point)
        edit(cell, cell == editing ? .point(point) : .at(place < text.places.count ? text.places[place] : .max))
        if event.clickCount > 1 { return editor.mouseDown(with: event) }
        let start = editor.selectedRange().location
        follow { event in
            let point = convert(event.locationInWindow, from: nil), now = item.layout.cell(at: inTable(point))
            if now != cell { choose(TableBlock(cell, now)) } else if block != nil { choose(TableBlock(cell)) } else {
                let end = editor.characterIndexForInsertion(at: convert(point, to: editor))
                editor.setSelectedRange(NSRange(location: min(start, end), length: abs(end - start)))
            }
        }
    }

    /// Calls back as the mouse is dragged, until it is let go. Returns false if ⎋ was pressed.
    @discardableResult
    private func follow(_ moved: (NSEvent) -> Void) -> Bool {
        while let event = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .keyDown]) {
            switch event.type {
            case .leftMouseDragged: moved(event)
            case .leftMouseUp: return true
            default: if event.keyCode == 53 { return false }
            }
        }
        return true
    }

    /// A click on a handle chooses its row or column, and dragging moves it.
    private func press(_ part: Part, _ event: NSEvent) {
        let isRow: Bool, from: Int
        switch part {
        case .addRow: return tables.change(.rowBelow, in: item, TableBlock(table.last))
        case .addColumn: return tables.change(.columnRight, in: item, TableBlock(Cell(row: -1, column: table.last.column)))
        case .row(let n): (isRow, from) = (true, n)
        case .column(let n): (isRow, from) = (false, n)
        }
        // Rows have the headings above them, which stay first.
        let edges = isRow ? Array(item.layout.rows.dropFirst()) : item.layout.columns
        var gap: Int?
        let pressed = event.locationInWindow
        let isDone = follow { event in
            let point = inTable(convert(event.locationInWindow, from: nil)), at = isRow ? point.y : point.x
            // A click can shake a little.
            guard gap != nil || hypot(event.locationInWindow.x - pressed.x, event.locationInWindow.y - pressed.y) > 3 else { return }
            let nearest = edges.indices.min { abs(edges[$0] - at) < abs(edges[$1] - at) }!
            gap = nearest
            moving = (part, nearest == from || nearest == from + 1 ? nil : edges[nearest])
        }
        moving = nil
        guard isDone else { return }
        guard let gap else {
            return choose(isRow ? TableBlock(Cell(row: from, column: 0), Cell(row: from, column: table.last.column)) : TableBlock(Cell(row: -1, column: from), Cell(row: table.last.row, column: from)))
        }
        // Past itself, it is one place less once it has left where it was.
        let to = gap > from ? gap - 1 : gap
        guard to != from else { return }
        tables.write(item, isRow ? table.moved(row: from, to: to) : table.moved(column: from, to: to), isRow ? Cell(row: to, column: 0) : Cell(row: -1, column: to))
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil), cell = item.layout.cell(at: inTable(point))
        // Within a block, the menu is about all of it.
        if block?.contains(cell) != true { edit(cell, .end) }
        super.rightMouseDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.allowsContextMenuPlugIns = false
        menu.addItem(withTitle: "Cut", action: #selector(cut(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Copy", action: #selector(copy(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Paste", action: #selector(paste(_:)), keyEquivalent: "")
        TableMenu.add(to: menu)
        return menu
    }

    override func scrollWheel(with event: NSEvent) {
        guard mostOffset > 0, abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return super.scrollWheel(with: event) }
        offset = min(max(offset - event.scrollingDeltaX, 0), mostOffset)
    }

    // MARK: Dropping

    /// Files go in after the table. Text has no place in the lines behind it.
    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        info.draggingPasteboard.types?.contains(.fileURL) == true ? tables.textView.draggingEntered(info) : []
    }

    override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation { draggingEntered(info) }
    override func performDragOperation(_ info: NSDraggingInfo) -> Bool { tables.textView.performDragOperation(info) }
}
