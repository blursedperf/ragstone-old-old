import AppKit

/// The keyboard in a table, as in Reedlight: Tab and the arrows go from cell to cell, Return goes down a row, and
/// Shift with the arrows chooses a block.
extension TableView {
    private static let steps: [NSEvent.SpecialKey: (row: Int, column: Int)] = [.upArrow: (-1, 0), .downArrow: (1, 0), .leftArrow: (0, -1), .rightArrow: (0, 1)]
    private var last: Cell { table.last }

    /// ⌥ with an arrow moves the row or column. ⌥↩ adds a row, and ⇧⌥↩ a column.
    func changeKey(_ event: NSEvent) -> Bool {
        let held = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if ["\r", "\u{3}"].contains(event.charactersIgnoringModifiers), held.contains(.option), held.isSubset(of: [.option, .shift]) {
            tables.change(held.contains(.shift) ? .columnRight : .rowBelow)
            return true
        }
        guard held == .option else { return false }
        let changes: [NSEvent.SpecialKey: TableChange] = [.upArrow: .moveRowUp, .downArrow: .moveRowDown, .leftArrow: .moveColumnLeft, .rightArrow: .moveColumnRight]
        guard let change = event.specialKey.flatMap({ changes[$0] }) else { return false }
        if tables.can(change) { tables.change(change) }
        return true
    }

    /// Keys in a cell that lead out of it. Returns false for the cell to act on.
    func command(_ selector: Selector) -> Bool {
        guard let cell = editing, !editor.hasMarkedText() else { return false }
        if tables.cellCompleter.handle(selector) { return true }
        let caret = editor.selectedRange(), length = editor.string.utf16.count
        switch selector {
        case #selector(NSResponder.insertTab(_:)):
            if cell == last { tables.change(.rowBelow, then: Cell(row: cell.row + 1, column: 0)) } else { edit(next(cell), .end) }
        case #selector(NSResponder.insertBacktab(_:)):
            if cell != Cell(row: -1, column: 0) { edit(previous(cell), .end) }
        case #selector(NSResponder.insertNewline(_:)):
            // ⇧↩ comes as the same command.
            if NSApp.currentEvent?.type == .keyDown, NSApp.currentEvent?.modifierFlags.contains(.shift) == true { return lineBreak() }
            if cell.row < last.row { edit(Cell(row: cell.row + 1, column: cell.column), .start) } else { finishRow(cell) }
        case #selector(NSResponder.insertLineBreak(_:)): return lineBreak()
        case #selector(NSResponder.moveUp(_:)):
            guard editor.isAtEdge(top: true) else { return false }
            if cell.row >= 0 { edit(Cell(row: cell.row - 1, column: cell.column), .across(caretX, top: false)) } else { tables.leave(item, after: false) }
        case #selector(NSResponder.moveDown(_:)):
            guard editor.isAtEdge(top: false) else { return false }
            if cell.row < last.row { edit(Cell(row: cell.row + 1, column: cell.column), .across(caretX, top: true)) } else { tables.leave(item, after: true) }
        case #selector(NSResponder.moveLeft(_:)):
            guard caret.length == 0, caret.location == 0 else { return false }
            if cell != Cell(row: -1, column: 0) { edit(previous(cell), .end) } else { tables.leave(item, after: false) }
        case #selector(NSResponder.moveRight(_:)):
            guard caret.length == 0, caret.location == length else { return false }
            if cell != last { edit(next(cell), .start) } else { tables.leave(item, after: true) }
        case #selector(NSResponder.moveUpAndModifySelection(_:)): extend(from: cell, -1, 0)
        case #selector(NSResponder.moveDownAndModifySelection(_:)): extend(from: cell, 1, 0)
        case #selector(NSResponder.moveLeftAndModifySelection(_:)):
            guard caret.location == 0, caret.length == 0 else { return false }
            extend(from: cell, 0, -1)
        case #selector(NSResponder.moveRightAndModifySelection(_:)):
            guard caret.location == length else { return false }
            extend(from: cell, 0, 1)
        case #selector(NSResponder.cancelOperation(_:)): tables.leave(item, after: true)
        default: return false
        }
        return true
    }

    private var caretX: CGFloat { editor.firstRect(forCharacterRange: editor.selectedRange(), actualRange: nil).minX }

    private func next(_ cell: Cell) -> Cell { cell.column < last.column ? Cell(row: cell.row, column: cell.column + 1) : Cell(row: cell.row + 1, column: 0) }
    private func previous(_ cell: Cell) -> Cell { cell.column > 0 ? Cell(row: cell.row, column: cell.column - 1) : Cell(row: cell.row - 1, column: last.column) }

    private func lineBreak() -> Bool {
        editor.insertText("\n", replacementRange: editor.selectedRange())
        return true
    }

    /// Return on the last row adds another. If the last row is empty, it goes, and the table is finished.
    private func finishRow(_ cell: Cell) {
        if table.rows.count > 1, table.rows[cell.row].allSatisfy(\.isEmpty) {
            tables.change(.deleteRow)
            tables.leave(item, after: true)
        } else { tables.change(.rowBelow) }
    }

    // MARK: Blocks of cells

    private func extend(from cell: Cell, _ rows: Int, _ columns: Int) {
        choose(TableBlock(cell, table.fitted(Cell(row: cell.row + rows, column: cell.column + columns))))
    }

    func choose(_ block: TableBlock) {
        self.block = block
        if window?.firstResponder !== self { window?.makeFirstResponder(self) }
        tables.keepPlace(item, block.to)
        reveal(block.to)
        let size = "\(block.rows.count) by \(block.columns.count) cells chosen"
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: size])
    }

    override func resignFirstResponder() -> Bool {
        block = nil
        return super.resignFirstResponder()
    }

    override func keyDown(with event: NSEvent) {
        guard let block, !changeKey(event) else { return }
        let held = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard held.isSubset(of: .shift) else { return super.keyDown(with: event) }
        if let step = event.specialKey.flatMap({ Self.steps[$0] }) {
            let to = table.fitted(Cell(row: block.to.row + step.row, column: block.to.column + step.column))
            return held.contains(.shift) ? choose(TableBlock(block.from, to)) : edit(to, .end)
        }
        switch event.specialKey {
        case .delete, .backspace, .deleteForward: return delete(nil)
        case .tab, .backTab, .carriageReturn, .enter: return edit(block.to, .end)
        default: break
        }
        if event.keyCode == 53 { return edit(block.from, .end) }
        guard let text = event.characters, text.unicodeScalars.allSatisfy({ $0.value >= 32 && !(0xF700...0xF8FF).contains($0.value) && $0.value != 127 }), !text.isEmpty else { return super.keyDown(with: event) }
        // Typing starts the first cell again, as in a spreadsheet.
        edit(block.from, .end)
        editor.setSelectedRange(NSRange(location: 0, length: editor.string.utf16.count))
        editor.keyDown(with: event)
    }

    override func selectAll(_ sender: Any?) {
        if block == table.whole { note?.window?.makeFirstResponder(note); note?.selectAll(sender) } else { choose(table.whole) }
    }

    @objc func copy(_ sender: Any?) {
        if let block { NSPasteboard.general.setPrivately(table.text(of: block)) }
    }

    @objc func cut(_ sender: Any?) {
        copy(sender)
        delete(sender)
    }

    /// Empties the cells, or takes the table away if all of it is chosen.
    @objc func delete(_ sender: Any?) {
        guard let block else { return }
        if block == table.whole { return tables.change(.deleteTable) }
        if let filled = table.filled(block, with: [[""]]) { tables.write(item, filled.table, block.to) }
    }

    @objc func paste(_ sender: Any?) {
        guard let block, let text = NSPasteboard.general.string(forType: .string) else { return }
        fill(block, with: MarkdownTable.cells(pasted: text) ?? [[MarkdownTable.written(text.hasSuffix("\n") ? String(text.dropLast()) : text)]])
    }

    /// Text pasted in a cell. Returns false if it is not cells, so should go in as text.
    func pasteCells(_ text: String) -> Bool {
        guard let editing, let cells = MarkdownTable.cells(pasted: text) else { return false }
        fill(TableBlock(editing), with: cells)
        return true
    }

    /// What was pasted stays chosen.
    private func fill(_ block: TableBlock, with cells: [[String]]) {
        guard let filled = table.filled(block, with: cells) else { return NSSound.beep() }
        tables.write(item, filled.table, block.to)
        choose(filled.block)
    }
}
