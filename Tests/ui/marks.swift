import AppKit

/// Marks show only beside the caret, in notes and in the cells of tables. Callouts are drawn as boxes.
func testMarks() throws {
    let file = notes.appendingPathComponent("Marks.md")
    let start = "# Title\n\nOne **bold *and* more** then `code` and [[Tools|label]] end\n\n- Item **x**\n- [ ] Task\n12. Twelve\n\n> Quoted *text*\n\n---\n\n**First** word\n\n| A | B |\n|---|---|\n| a **b** c | **d** |\n\n> [!warning] Mind the *step*\n> Second line\n> - and a list\n\n> [!tip]\n> No title\n\nLast\n"
    try Data(start.utf8).write(to: file)
    main.use(notes)
    _ = main.open(file)
    window.makeFirstResponder(view)
    let ns = view.string as NSString
    func at(_ needle: String, _ offset: Int = 0) { view.setSelectedRange(NSRange(location: ns.range(of: needle).location + offset, length: 0)) }
    func sees(_ line: String, _ expected: String, _ message: String) { check(shown(line) == expected, "\(message): \(shown(line))") }
    let plain = "One bold and more then code and label end"

    at("Last")
    spin()
    sees("One", plain, "all hidden")
    at("One")
    sees("One", plain, "still hidden with the caret on the line")
    at("**bold")
    sees("One", "One **bold and more** then code and label end", "right before it")
    at("bold", 2)
    sees("One", "One **bold and more** then code and label end", "in it")
    at("*and*", 2)
    sees("One", "One **bold *and* more** then code and label end", "one within another")
    at(" then")
    sees("One", "One **bold and more** then code and label end", "right after it")
    at("then")
    sees("One", plain, "and hidden again a step away")
    at("`code", 3)
    sees("One", "One bold and more then `code` and label end", "code")
    at("label", 1)
    sees("One", "One bold and more then code and [[Tools|label]] end", "a link")
    snap("60-marks")
    // With real keys
    at("**bold", -1)
    sees("One", plain, "a step before")
    view.moveRight(nil)
    sees("One", "One **bold and more** then code and label end", "→ shows them")
    view.moveRight(nil)
    check(view.selectedRange().location == ns.range(of: "**bold").location + 1, "and goes on through them: \(view.selectedRange()) after \(ns.range(of: "**bold"))")
    view.moveLeft(nil)
    view.moveLeft(nil)
    sees("One", plain, "← hides them")
    view.setSelectedRange(NSRange(location: ns.range(of: "One").location, length: ns.range(of: "bold").location - ns.range(of: "One").location))
    sees("One", "One **bold and more** then code and label end", "a selection that reaches them")

    // Marks that start a line
    at("Title", 1)
    sees("Title", "Title", "in a heading")
    at("Title")
    sees("Title", "# Title", "at its start")
    at("Item", 1)
    sees("Item", "• Item x", "in a list")
    at("- Item")
    sees("Item", "- Item x", "at its bullet")
    at("Task")
    sees("Task", "☐ Task", "a task keeps its box")
    at("- [ ] Task", 3)
    sees("Task", "- [ ] Task", "until the caret is in it")
    at("Quoted", 2)
    sees("Quoted", "Quoted text", "in a quote")
    at("---")
    sees("---", "---", "a rule")
    at("**First")
    func top() -> CGFloat {
        layout.ensureLayout(for: view.textContainer!)
        return layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: ns.range(of: "First").location), effectiveRange: nil).minY
    }
    let y = top()
    at("word\n\n|")
    sees("First", "First word", "marks that start a paragraph")
    check(y == top(), "which stays on its line: \(y) \(top())")

    // Typing
    at("Last", 4)
    for c in " ==hi== " { view.insertText(String(c), replacementRange: view.selectedRange()) }
    sees("Last", "Last hi ", "hidden once typed past")
    view.insertText("\n## ", replacementRange: view.selectedRange())
    sees("## ", "## ", "a heading being begun")
    view.insertText("H", replacementRange: view.selectedRange())
    sees("## H", "H", "reads as one from its first letter")
    let linkPlace = ns.range(of: "label").location
    let mark = storage.attribute(.mdLink, at: linkPlace, effectiveRange: nil) as? LinkMark
    check(mark?.needsCommand == false, "a click follows a link the caret is not in")

    // In a cell
    let tables = editor.tables, cell = tables.editor
    func inCell() -> String {
        let layout = cell.layoutManager!, text = cell.string as NSString
        layout.ensureLayout(for: cell.textContainer!)
        return (0..<layout.numberOfGlyphs).filter { !layout.propertyForGlyph(at: $0).contains(.null) }.map { layout.characterIndexForGlyph(at: $0) }
            .filter { cell.textStorage!.attribute(.mdCollapsed, at: $0, effectiveRange: nil) == nil }.map { text.substring(with: NSRange(location: $0, length: 1)) }.joined()
    }
    wait(4) { tables.items.first?.view != nil }
    tables.edit(tables.items[0], .init(row: 0, column: 0), .start)
    check(inCell() == "a b c", "a cell hides marks too: \(inCell())")
    cell.setSelectedRange(NSRange(location: 4, length: 0))
    check(inCell() == "a **b** c", "beside the caret they show: \(inCell())")
    cell.setSelectedRange(NSRange(location: 9, length: 0))
    check(inCell() == "a b c", "and go again")
    snap("61-cell")
    tables.edit(tables.items[0], .init(row: 0, column: 1), .end)
    check(inCell() == "**d**", "at the end of one: \(inCell())")

    // Callouts
    window.makeFirstResponder(view)
    at("One")
    sees("Mind", "Mind the step", "a callout's title")
    sees("[!tip]", "Tip", "its kind, if it has none")
    func box(_ needle: String) -> Decoration? { storage.attribute(.mdDecoration, at: ns.range(of: needle).location, effectiveRange: nil) as? Decoration }
    check(box("Mind")?.callout == .warning && box("Second")?.callout == .warning && box("and a list")?.callout == .warning && box("No title")?.callout == .tip && box("Quoted")?.callout == nil, "boxes")
    snap("62-callouts")
    at("[!warning]", 3)
    sees("Mind", "[!warning] Mind the step", "the caret shows its kind")
    window.appearance = NSAppearance(named: .darkAqua)
    snap("63-dark")
}
