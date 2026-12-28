import AppKit

/// The commands for tables, which work on the cell or block of cells with the keyboard.
extension CommandList {
    static let tables = Menu(title: "Table", groups: [
        [Command("editor:insert-table", "Insert Table", #selector(EditorTextView.insertTable(_:)), aliases: ["New table", "Grid"])],
    ] + tableGroups)

    static let tableGroups: [[Command]] = [
        [change("row-below", "Add Row Below", .rowBelow), change("row-above", "Add Row Above", .rowAbove),
         change("column-right", "Add Column Right", .columnRight), change("column-left", "Add Column Left", .columnLeft)],
        [change("duplicate-row", "Duplicate Row", .duplicateRow), change("move-row-up", "Move Row Up", .moveRowUp), change("move-row-down", "Move Row Down", .moveRowDown),
         change("move-column-left", "Move Column Left", .moveColumnLeft), change("move-column-right", "Move Column Right", .moveColumnRight)],
        [change("align-left", "Align Column Left", .alignLeft), change("align-center", "Centre Column", .alignCenter, ["Center", "Align"]),
         change("align-right", "Align Column Right", .alignRight), change("align-none", "Clear Column Alignment", .alignPlain)],
        [change("sort-asc", "Sort Column A to Z", .sortUp, ["Ascending"]), change("sort-desc", "Sort Column Z to A", .sortDown, ["Descending"])],
        [change("delete-row", "Delete Row", .deleteRow, ["Remove"]), change("delete-column", "Delete Column", .deleteColumn, ["Remove"]),
         change("delete", "Delete Table", .deleteTable, ["Remove"])],
    ]

    private static func change(_ id: String, _ title: String, _ change: TableChange, _ aliases: [String] = []) -> Command {
        Command("editor:table-" + id, title, #selector(EditorTextView.changeTable(_:)), tag: change.rawValue, aliases: aliases + ["Table"])
    }
}

extension EditorTextView {
    @objc func insertTable(_ sender: Any?) { tables?.insert(MarkdownTable(columns: 3, rows: 2)) }

    @objc func changeTable(_ sender: Any?) {
        guard let tag = (sender as? NSMenuItem)?.tag, let change = TableChange(rawValue: tag) else { return }
        tables?.change(change)
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(changeTable(_:)): TableChange(rawValue: item.tag).map { tables?.can($0) == true } ?? false
        case #selector(insertTable(_:)): tables?.canInsert == true
        default: super.validateUserInterfaceItem(item)
        }
    }

    // MARK: Going into a table with the arrows

    override func moveDown(_ sender: Any?) { arriving(.above(caretX)) { super.moveDown(sender) } }
    override func moveUp(_ sender: Any?) {
        if isOnFirstLine, leaveUpwards() { return }
        arriving(.below(caretX)) { super.moveUp(sender) }
    }
    override func moveRight(_ sender: Any?) { arriving(.start) { super.moveRight(sender) } }
    override func moveLeft(_ sender: Any?) { arriving(.end) { super.moveLeft(sender) } }

    /// With no box of properties above it.
    private var isOnFirstLine: Bool {
        let caret = selectedRange(), length = string.utf16.count
        guard caret.length == 0, properties?.isDrawn != true, let layoutManager else { return false }
        if length == 0 { return true }
        if caret.location == length, layoutManager.extraLineFragmentTextContainer != nil { return false }
        let glyph = layoutManager.glyphIndexForCharacter(at: min(caret.location, length - 1))
        return layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY <= layoutManager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).minY + 0.5
    }

    private func arriving(_ way: TableCoordinator.Arrival, _ move: () -> Void) {
        tables?.arrival = way
        move()
        tables?.arrival = nil
    }

    /// On the screen.
    private var caretX: CGFloat { firstRect(forCharacterRange: selectedRange(), actualRange: nil).minX }
}
