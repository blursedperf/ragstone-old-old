import AppKit

/// Where a table's cell is typed in. There is one for each note, which goes from cell to cell.
final class CellEditor: MarkdownTextView {
    /// The table it is in.
    weak var table: TableView?
    var isFilling = false
    /// The mouse is down, so the marks that show stay as they are. Text would move under the pointer.
    var isTracking = false
    private var shownAt: NSRange?

    static func make() -> CellEditor {
        let storage = NSTextStorage(), layout = MarkdownLayoutManager(), container = NSTextContainer(size: NSSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        let editor = CellEditor(frame: .zero, textContainer: container)
        editor.harden()
        editor.drawsBackground = false
        // What is typed is undone in the note.
        editor.allowsUndo = false
        editor.isVerticallyResizable = false
        editor.textContainerInset = .zero
        editor.textContainer?.lineFragmentPadding = 0
        return editor
    }

    func apply(_ theme: Theme) {
        insertionPointColor = theme.color(.text)
        selectedTextAttributes = [.backgroundColor: theme.color(.selection)]
    }

    func fill(_ text: String) {
        isFilling = true
        shownAt = nil
        string = text
        isFilling = false
    }

    /// Colours what is typed, without changing it, and hides the marks the caret is not beside.
    func style(_ typed: NSAttributedString) {
        guard let storage = textStorage, storage.length == typed.length, !hasMarkedText() else { return }
        if !isTracking { shownAt = selectedRange() }
        let text = NSMutableAttributedString(attributedString: typed), units = Array(typed.string.utf16)
        // As in a note, marks that begin a line are collapsed.
        var leading: Set<Int> = [0]
        for mark in InlineParser.parse(units).marks where shownAt.map({ Reveal.touches(mark.of, $0) }) != true {
            let start = mark.range.lowerBound, isLeading = leading.contains(start) || units[start - 1] == U.lf
            if isLeading { leading.insert(mark.range.upperBound) }
            text.addAttribute(isLeading ? .mdCollapsed : .mdHidden, value: true, range: NSRange(mark.range))
        }
        guard !storage.isEqual(to: text) else { return }
        storage.beginEditing()
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, range, _ in storage.setAttributes(attributes, range: range) }
        storage.endEditing()
    }

    /// The link at a point in it.
    func link(at point: NSPoint) -> NoteLink? {
        character(at: point).flatMap { textStorage?.attribute(.mdLink, at: $0, effectiveRange: nil) as? LinkMark }?.target
    }

    // MARK: The keyboard

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { table?.editorBegan() }
        return ok
    }

    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok { table?.editorEnded() }
        return ok
    }

    override func keyDown(with event: NSEvent) {
        if !hasMarkedText(), table?.changeKey(event) == true { return }
        super.keyDown(with: event)
    }

    override func doCommand(by selector: Selector) {
        if table?.command(selector) != true { super.doCommand(by: selector) }
    }

    override func selectAll(_ sender: Any?) {
        // With all of the cell selected already, all of the table.
        if selectedRange().length == string.utf16.count { table?.selectAll(sender) } else { super.selectAll(sender) }
    }

    /// Whether the caret is on the first or last line of the cell.
    func isAtEdge(top: Bool) -> Bool {
        guard let layoutManager, let textContainer else { return true }
        layoutManager.ensureLayout(for: textContainer)
        return top ? caret.minY < 2 : caret.maxY > max(layoutManager.usedRect(for: textContainer).maxY, layoutManager.extraLineFragmentRect.maxY) - 2
    }

    /// In its own coordinates.
    var caret: NSRect {
        guard let layoutManager, let textContainer else { return .zero }
        let place = selectedRange().location, length = string.utf16.count
        if place == length, layoutManager.extraLineFragmentTextContainer != nil { return layoutManager.extraLineFragmentRect }
        guard length > 0 else { return .zero }
        let glyph = layoutManager.glyphIndexForCharacter(at: min(place, length - 1))
        let line = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let box = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer)
        return NSRect(x: place == length ? box.maxX : box.minX, y: line.minY, width: 0, height: line.height)
    }

    // MARK: Mouse, pasting and finding

    override func mouseDown(with event: NSEvent) {
        if event.clickCount > 1 { super.mouseDown(with: event) } else { table?.mouseDown(with: event) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event)
        if let menu { TableMenu.add(to: menu) }
        return menu
    }

    override func paste(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        if table?.pasteCells(text) == true { return }
        // A copied line brings its line break along.
        let line = text.hasSuffix("\n") ? String(text.dropLast()) : text
        insertText(line, replacementRange: selectedRange())
    }

    /// Finding is in the whole note.
    override func performFindPanelAction(_ sender: Any?) { table?.note?.performFindPanelAction(sender) }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        item.action == #selector(performFindPanelAction(_:)) ? table?.note?.validateUserInterfaceItem(item) ?? false : super.validateUserInterfaceItem(item)
    }
}

/// What a right-click on a cell adds to the menu. The Table menu has the same commands.
enum TableMenu {
    static func add(to menu: NSMenu) {
        for group in CommandList.tableGroups {
            menu.addItem(.separator())
            for command in group { menu.addItem(withTitle: command.title, action: command.action, keyEquivalent: "").tag = command.tag }
        }
    }
}
