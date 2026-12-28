import AppKit

/// The / menu.
func testSlash() throws {
    let file = notes.appendingPathComponent("Slash.md"), slash = editor.slash
    try Data().write(to: file)
    main.use(notes)
    _ = main.open(file)
    window.makeFirstResponder(view)
    spin()
    func type(_ s: String) { for c in s { view.insertText(String(c), replacementRange: view.selectedRange()) } }
    func press(_ command: Selector) { view.doCommand(by: command) }
    let enter = #selector(NSResponder.insertNewline(_:)), escape = #selector(NSResponder.cancelOperation(_:)), down = #selector(NSResponder.moveDown(_:))
    func reset(_ text: String = "") {
        window.makeFirstResponder(view)
        view.replace(NSRange(location: 0, length: view.string.utf16.count), with: text)
        view.setSelectedRange(NSRange(location: view.string.utf16.count, length: 0))
        spin()
    }
    func choose(_ typed: String, _ name: String) {
        type(typed)
        check(slash.isOpen && slash.matches.first?.name == name, "\(typed) finds \(name): \(slash.matches.first?.name ?? "nothing")")
        spin() // closes the undo group
        press(enter)
        spin()
    }

    type("/")
    check(slash.isOpen && slash.matches.count == SlashMenu.items().count, "opens on /")
    snap("70-slash")
    for panel in window.childWindows ?? [] { shot(panel, "71-menu") }
    press(down)
    press(enter)
    check(view.string == "## " && !slash.isOpen, "↓ and ↩ put in the second: \(view.string)")
    reset("Duty of care")
    choose(" /h2", "Heading 2")
    check(view.string == "## Duty of care" && view.selectedRange().location == 15, "a line becomes a heading: \(view.string)")
    reset("- Water")
    choose(" /todo", "Task")
    check(view.string == "- [ ] Water", "a list item becomes a task: \(view.string)")
    reset()
    choose("/callout", "Callout")
    type("Title")
    press(enter)
    type("Text")
    check(view.string == "> [!note] Title\n> Text" && (storage.attribute(.mdDecoration, at: view.string.utf16.count - 1, effectiveRange: nil) as? Decoration)?.callout == .note, "a callout goes on: \(view.string)")
    reset()
    choose("/warn", "Warning callout")
    press(enter)
    check(view.string == "> [!warning] \n> ", "and on with no title: \(view.string)")

    // Tables
    reset("Notes")
    choose(" /tab", "Table")
    check(view.string.hasPrefix("Notes\n\n|     |     |     |\n") && window.firstResponder === editor.tables.editor, "a table, ready to type in: \(view.string)")
    view.undoManager!.undo()
    spin()
    check(view.string == "Notes /tab", "undone in one step: \(view.string)")
    reset()
    choose("/table 4x5", "Table (4 × 5)")
    check(editor.tables.items.first?.found.table.header.count == 4 && editor.tables.items.first?.found.table.rows.count == 5, "of any size")

    // Blocks and what goes in at the caret
    reset("Notes")
    choose(" /case", "Case brief")
    check(view.string.hasPrefix("Notes\n\n## Facts\n\n\n\n## Issues") && view.selectedRange().location == 17, "headings: \(view.selectedRange())")
    reset("See")
    choose(" /link", "Link to a note")
    check(view.string == "See [[]]" && view.selectedRange().location == 6, "a link: \(view.string)")

    // When it stays out of the way
    reset()
    type("and/or 1/2 this / that")
    check(!slash.isOpen, "not in words, or after a space")
    reset()
    type("/ta")
    press(escape)
    check(!slash.isOpen, "Escape closes it")
    type("b")
    check(!slash.isOpen && view.string == "/tab", "for good")
    reset("```\ncode\n")
    type("/h")
    check(!slash.isOpen, "not in code")
    reset("Word")
    view.openSlashMenu(nil)
    check(slash.isOpen && view.string == "Word /", "from the menu bar")
    view.setSelectedRange(NSRange(location: 0, length: 0))
    check(!slash.isOpen, "closes when the caret leaves")
}
