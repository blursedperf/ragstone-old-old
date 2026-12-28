import AppKit

/// What puts a table back as it was. Typing in one cell is undone all together.
final class TableUndo {
    let start: Int, text: String
    /// Where the keyboard was before the change, and after it.
    let from: MarkdownTable.Cell, cell: MarkdownTable.Cell
    /// Of what is there now.
    var length: Int
    var lastTyped = Date()
    init(start: Int, length: Int, text: String, from: MarkdownTable.Cell, cell: MarkdownTable.Cell) {
        (self.start, self.length, self.text, self.from, self.cell) = (start, length, text, from, cell)
    }
}

/// Changes to the note that come from its tables.
extension TableCoordinator {
    // MARK: Places in the text

    private var text: NSString { textView.string as NSString }

    /// Each line of the table in the note.
    private func lines(_ item: Item) -> [(start: Int, units: [UInt16])] {
        let range = item.found.range, units = Array(text.substring(with: range).utf16)
        return BlockParser.parse(units).prefix(item.found.count).map { (range.location + $0.start + $0.shape.quoteLength, Array(units[($0.start + $0.shape.quoteLength)..<($0.start + $0.shape.contentLength)])) }
    }

    func cell(at location: Int, in item: Item) -> (cell: MarkdownTable.Cell, place: Int) {
        let lines = lines(item), n = lines.lastIndex { $0.start <= location } ?? 0, at = max(0, location - lines[n].start), units = lines[n].units
        let column = min(MarkdownTable.column(at: at, in: units), item.found.table.last.column), ranges = MarkdownTable.ranges(units)
        // The dashes belong to the headings.
        guard n != 1, ranges.indices.contains(column) else { return (.init(row: max(-1, n - 2), column: column), 0) }
        let before = units[ranges[column].lowerBound..<min(max(at, ranges[column].lowerBound), ranges[column].upperBound)]
        return (.init(row: n == 0 ? -1 : n - 2, column: column), MarkdownTable.typed(String(decoding: before, as: UTF16.self)).utf16.count)
    }

    /// Keeps the note's own caret in the cell, so that what works at the caret works there.
    func keepPlace(_ item: Item, _ cell: MarkdownTable.Cell) {
        let line = lines(item)[cell.row < 0 ? 0 : cell.row + 2], ranges = MarkdownTable.ranges(line.units)
        isPlacing = true
        textView.setSelectedRange(NSRange(location: line.start + (ranges.indices.contains(cell.column) ? ranges[cell.column].lowerBound : line.units.count), length: 0))
        isPlacing = false
        textView.showsCaret = false
    }

    func lastCell(in item: Item) -> MarkdownTable.Cell? {
        let caret = textView.selectedRange().location
        return NSLocationInRange(caret, item.found.range) ? cell(at: caret, in: item).cell : nil
    }

    // MARK: Writing

    /// Writes the table as it is to be, and stays in `cell`.
    func write(_ item: Item, _ table: MarkdownTable, _ cell: MarkdownTable.Cell, isTyping: Bool = false) {
        let range = item.found.range, old = text.substring(with: range), new = table.lines.joined(separator: item.found.lineBreak)
        guard let edit = TextEdit.between(Array(old.utf16), Array(new.utf16)) else { return }
        if isTyping, let run, run.cell == cell, run.start == range.location, run.lastTyped.timeIntervalSinceNow > -3 {
            (run.length, run.lastTyped) = (new.utf16.count, Date())
        } else {
            let undo = TableUndo(start: range.location, length: new.utf16.count, text: old, from: lastCell(in: item) ?? cell, cell: cell)
            register(undo)
            run = isTyping ? undo : nil
        }
        silently { textView.replace(NSRange(location: range.location + edit.range.location, length: edit.range.length), with: edit.text) }
        settle()
        if let now = items.first(where: { $0.found.range.location == range.location }) { keepPlace(now, now.found.table.fitted(cell)) }
    }

    /// The text view does not keep its own undo for these, which would be a step for every key.
    private func silently(_ change: () -> Void) {
        textView.breakUndoCoalescing()
        undo?.disableUndoRegistration()
        isWriting = true
        change()
        isWriting = false
        undo?.enableUndoRegistration()
    }

    /// Makes room for a table that is now a different size.
    private func settle() {
        layout()
        schedule()
    }

    func endRun() { run = nil }

    private func register(_ step: TableUndo) {
        undo?.registerUndo(withTarget: self) { $0.restore(step) }
    }

    private func restore(_ step: TableUndo) {
        endRun()
        let range = NSRange(location: step.start, length: step.length)
        guard NSMaxRange(range) <= text.length else { return }
        // Registered while undoing, this is what redoes it.
        register(TableUndo(start: step.start, length: step.text.utf16.count, text: text.substring(with: range), from: step.cell, cell: step.from))
        silently { textView.replace(range, with: step.text) }
        settle()
        guard let item = items.first(where: { $0.found.range.location == step.start }) else { return textView.setSelectedRange(NSRange(location: step.start, length: 0)) }
        edit(item, item.found.table.fitted(step.from), .end)
    }

    // MARK: Typing in a cell

    func undoManager(for view: NSTextView) -> UndoManager? { undo }

    func textDidChange(_ notification: Notification) {
        guard !editor.isFilling, !editor.hasMarkedText(), let view = editor.table, let cell = view.editing else { return }
        var table = view.table
        table[cell] = MarkdownTable.written(editor.string)
        if table == view.table { resize(view.item) } else { write(view.item, table, cell, isTyping: true) }
        cellCompleter.typed()
        view.reveal(cell)
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        guard !editor.isFilling else { return }
        cellCompleter.caretMoved()
        editor.table?.placeEditor()
    }

    // MARK: Commands

    /// The table and cells that commands are about: those with the keyboard, or where the caret is.
    private var current: (item: Item, block: TableBlock)? {
        for item in items { if let view = item.view, let block = view.block ?? view.editing.map({ TableBlock($0) }) { return (item, block) } }
        let caret = textView.selectedRange()
        guard let item = items.first(where: { $0.found.range.location <= caret.location && NSMaxRange(caret) <= NSMaxRange($0.found.range) }) else { return nil }
        return (item, TableBlock(cell(at: caret.location, in: item).cell))
    }

    func can(_ change: TableChange) -> Bool {
        guard let current else { return false }
        return change == .deleteTable || current.item.found.table.changed(change, current.block) != nil
    }

    func change(_ change: TableChange, then cell: MarkdownTable.Cell? = nil) {
        if let current { self.change(change, in: current.item, current.block, then: cell) }
    }

    func change(_ change: TableChange, in item: Item, _ block: TableBlock, then cell: MarkdownTable.Cell? = nil) {
        if change == .deleteTable { return delete(item) }
        guard let (table, to) = item.found.table.changed(change, block) else { return NSSound.beep() }
        write(item, table, to)
        // The cells of a block that were aligned are still where they were.
        let isAligning = [.alignLeft, .alignCenter, .alignRight, .alignPlain].contains(change)
        if isAligning, !block.isOne { item.view?.choose(block) } else { edit(item, cell ?? to, .end) }
    }

    private func delete(_ item: Item) {
        endRun()
        let range = item.found.range
        // With an empty line on either side of it, one of them goes too.
        let before = text.substring(to: range.location), after = text.substring(from: NSMaxRange(range)), end = item.found.lineBreak
        var length = range.length
        if after.hasPrefix(end) { length += end.utf16.count }
        if after.hasPrefix(end + end), before.isEmpty || before.hasSuffix(end + end) { length += end.utf16.count }
        textView.window?.makeFirstResponder(textView)
        textView.breakUndoCoalescing()
        textView.replace(NSRange(location: range.location, length: length), with: "")
        textView.setSelectedRange(NSRange(location: range.location, length: 0))
    }

    /// Goes to the line before or after the table, adding one if there is none.
    func leave(_ item: Item, after: Bool) {
        endRun()
        textView.goPast(item.found.range, item.found.lineBreak, after: after)
    }

    // MARK: Inserting

    var canInsert: Bool { textView.window?.firstResponder === textView && current == nil && textView.isEditable }

    /// Puts a table on lines of its own at the caret, and goes to its first heading.
    func insert(_ table: MarkdownTable) {
        guard canInsert else { return NSSound.beep() }
        let start = textView.insertLines(table.lines)
        if let item = items.first(where: { $0.found.range.location == start }) { edit(item, .init(row: -1, column: 0), .start) }
    }

    // MARK: Keeping the text round a table apart from it

    /// Whether the note's text may be changed this way. Joining a line to a table would break the table, so the
    /// caret goes into it instead.
    func allows(_ range: NSRange, _ new: String) -> Bool {
        guard !isWriting, textView.window?.firstResponder === textView, undo?.isUndoing != true, undo?.isRedoing != true else { return true }
        for item in items where !item.isRaw {
            guard let side = DrawnLines.joined(item.found.range, by: range, new, in: text) else { continue }
            if new.isEmpty, range.length <= 2 { edit(item, side == .below ? item.found.table.last : .init(row: -1, column: 0), side == .below ? .end : .start) } else { NSSound.beep() }
            return false
        }
        return true
    }

    /// Takes all of a table that a selection from outside goes into.
    func snapped(_ new: NSRange, from old: NSRange) -> NSRange {
        isPlacing ? new : DrawnLines.snapped(new, from: old, round: items.filter { !$0.isRaw }.map(\.found.range), byMouse: textView.isTrackingMouse)
    }

    /// The nearest place that is not in a table.
    func outside(_ location: Int) -> Int {
        items.first { location >= $0.found.range.location && location <= NSMaxRange($0.found.range) }.map { NSMaxRange($0.found.range) } ?? location
    }
}
