import AppKit

/// The box of properties at the top of a note.
func testPropertiesBox() throws {
    let file = notes.appendingPathComponent("Case.md"), front = "---\n# About it\ntitle: Donoghue # short\ntags:\n  - torts\n  - duty\nyear: 1932\nread: false\ndue: 2026-12-28\n---\n"
    try Data((front + "# Facts\n\nA snail.\n").utf8).write(to: file)
    try Data("---\ncourt: HCA\ntags: [equity, torts]\nstatus: Draft\n---\nText\n".utf8).write(to: notes.appendingPathComponent("Other.md"))
    main.use(notes)
    wait(4) { main.indexer!.index.notes.count == 5 }
    _ = main.open(file)
    window.makeFirstResponder(view)
    let props = editor.properties, box = props.view, field = box.editor
    wait(3) { box.superview === view && box.frame.height > 0 } // Placed just after the note opens.
    var text: String { view.string }
    func press(_ key: String, _ held: NSEvent.ModifierFlags = [], _ code: UInt16 = 0) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
        window.firstResponder!.keyDown(with: event)
        spin(0.02)
    }
    func type(_ s: String) { for c in s { field.insertText(String(c), replacementRange: field.selectedRange()) } }
    func command(_ selector: Selector) { (window.firstResponder as! NSTextView).doCommand(by: selector); spin(0.02) }
    func clear() { field.insertText("", replacementRange: NSRange(location: 0, length: field.string.utf16.count)) }
    func undo() { view.undoManager!.undo(); spin() }
    let enter = #selector(NSResponder.insertNewline(_:)), escape = #selector(NSResponder.cancelOperation(_:)), goUp = #selector(NSResponder.moveUp(_:)), goLeft = #selector(NSResponder.moveLeft(_:)), goDown = #selector(NSResponder.moveDown(_:)), back = #selector(NSResponder.deleteBackward(_:))
    let up = "\u{F700}", left = "\u{F702}", right = "\u{F703}", body = front.utf16.count
    func on(_ focus: PropertiesView.Focus) -> Bool { window.firstResponder === box && box.focus == focus }

    // Drawn
    check(props.isDrawn && box.superview === view && box.kinds == [.text, .list, .number, .checkbox, .date], "drawn: \(box.kinds)")
    check(view.selectedRange().location == body + 8, "a note opens below them, and its heading: \(view.selectedRange())")
    func y(_ needle: String) -> CGFloat { layout.ensureLayout(for: view.textContainer!); return layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: (text as NSString).range(of: needle).location), effectiveRange: nil).minY + view.textContainerOrigin.y }
    check(box.frame.maxY < y("Facts") && box.frame.maxY > y("Facts") - 40, "with the text under it: \(box.frame) \(y("Facts"))")
    snap("80-properties")

    // About in them
    view.setSelectedRange(NSRange(location: body, length: 0))
    command(goUp)
    spin()
    check(on(.add), "↑ from the text: \(box.focus)")
    press(up)
    press(up)
    check(on(.value(3)), "up the values")
    press(left)
    press(left)
    check(on(.type(3)), "← to the kind")
    press(right)
    press(right)
    press("\r")
    check(text.contains("read: true\n") && on(.value(3)), "↩ checks a box")
    undo()
    check(text.hasPrefix(front) && props.isDrawn && view.selectedRange().length == 0 && view.selectedRange().location >= body, "undone, with nothing selected: \(view.selectedRange())")
    box.move(to: .value(2))
    press("\r")
    check(box.editing == .value(2) && field.string == "1932", "↩ types in a number")
    command(goUp)
    check(field.string == "1933", "↑ steps it")
    command(enter)
    check(text.contains("year: 1933\n") && on(.value(2)), "↩ saves")
    press("\r")
    clear()
    type("soon")
    command(enter)
    check(text.contains("year: 1933\n"), "not a number")
    press("\r")
    clear()
    command(escape)
    check(text.contains("year: 1933\n") && on(.value(2)), "⎋ puts it back")
    box.edit(.value(4))
    clear()
    type("5 Jan 2027")
    command(enter)
    check(text.contains("due: 2027-01-05\n"), "a date as people type it")
    box.edit(.value(0))
    clear()
    type("true")
    command(enter)
    check(text.contains("title: \"true\" # short\n") && box.kinds[0] == .text, "text stays text, and its comment stays")

    // Lists
    box.edit(.value(1))
    check(box.suggestions.rows.map(\.title) == ["equity"], "values in other notes: \(box.suggestions.rows.map(\.title))")
    type("new, ")
    check(text.contains("  - duty\n  - new\n") && box.editing == .value(1) && field.string.allSatisfy(\.isWhitespace), "a comma adds an item")
    snap("81-typing")
    clear()
    command(goDown)
    command(enter)
    check(text.contains("  - new\n  - equity\n"), "↓ and ↩ choose one: \(text.prefix(140))")
    command(back)
    command(back)
    check(text.contains("  - duty\nyear"), "⌫ takes the last away")
    command(enter)
    check(on(.value(1)), "↩ with nothing typed is done")
    func mouse(_ point: NSPoint) -> NSEvent { NSEvent.mouseEvent(with: .leftMouseDown, location: box.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
    let cross = box.layout.rows[1].chips[0].cross
    box.mouseDown(with: mouse(NSPoint(x: cross.midX, y: cross.midY)))
    check(text.contains("tags:\n  - duty\nyear"), "× takes one away")

    // Names and kinds
    box.edit(.name(0))
    clear()
    type("name")
    command(enter)
    check(text.contains("\nname: \"true\" # short") && on(.name(0)), "renames")
    box.edit(.name(0))
    clear()
    type("year")
    command(enter)
    check(text.contains("\nname: \"true\""), "not to a name there is")
    box.setKind(.text, 2)
    check(text.contains("year: \"1933\"") && box.kinds[2] == .text, "changes kind")
    box.setKind(.number, 2)
    check(text.contains("year: 1933\n") && on(.type(2)), "and back")
    press("\u{7F}", [], 51)
    check(!text.contains("year") && box.entries.count == 4, "⌫ removes one")
    undo()
    check(text.contains("year: 1933\n") && on(.name(2)), "undo brings it back, with the keyboard on it: \(box.focus)")
    check(view.selectedRange().length == 0 && view.selectedRange().location >= (text as NSString).range(of: "# Facts").location, "and nothing selected in the text")

    // Adding
    box.move(to: .add)
    press("\r")
    check(box.suggestions.rows.map(\.title).starts(with: ["court", "status"]) && !box.suggestions.rows.contains { $0.title == "year" }, "names in other notes: \(box.suggestions.rows.map(\.title))")
    type("status")
    command(enter)
    check(text.contains("\nstatus:\n---") && box.editing == .value(5), "one that is known has its kind")
    type("Final")
    command(enter)
    check(text.contains("\nstatus: Final\n---") && on(.add), "↩ goes on to the next: \(box.focus)")
    press("\r")
    type("Hearing date")
    command(enter)
    check(on(.kind) && box.draft?.choosing == .date, "a new name asks for its kind")
    snap("82-kinds")
    press(left)
    press("\r")
    check(text.contains("\nHearing date: false\n---") && box.kinds.last == .checkbox, "chosen with ← and ↩: \(text)")
    box.addRow()
    command(escape)
    check(box.draft == nil && box.entries.count == 7, "⎋ gives up")

    // Folding, the text, and YAML
    box.move(to: .header)
    let tall = box.frame.height
    press("\r")
    check(box.isCollapsed && box.frame.height < tall, "folds")
    snap("83-folded")
    press("\r")
    press("\u{1B}", [], 53)
    let start = (text as NSString).range(of: "# Facts").location
    check(window.firstResponder === view && view.selectedRange().location == start + 8, "⎋ goes to the text: \(view.selectedRange())")
    view.setSelectedRange(NSRange(location: start, length: 0))
    view.deleteBackward(nil)
    check(text.contains("---\n# Facts") && on(.add), "⌫ there does not join on")
    props.toBody()
    view.setSelectedRange(NSRange(location: start, length: 0))
    command(goLeft)
    spin()
    check(on(.add), "← goes to the box")
    window.makeFirstResponder(view)
    view.moveToBeginningOfDocument(nil)
    check(view.selectedRange().location == start, "the top is the text")
    props.editAsYAML()
    spin()
    check(props.isRaw && box.superview == nil && shown("Hearing") == "Hearing date: false" && window.firstResponder === view, "as YAML")
    snap("84-yaml")
    view.insertText("extra: 1\n", replacementRange: view.selectedRange())
    view.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
    spin()
    check(props.isDrawn && box.entries.first?.property.name == "extra", "drawn again with what was typed")
    view.setSelectedRange((text as NSString).range(of: "duty"))
    spin()
    check(props.isRaw, "shown as text when something is found in it")
    view.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
    view.selectAll(nil)
    check(view.selectedRange().length == text.utf16.count, "⌘A has all of it")
    check(editor.save() && disk(file) == text, "saves")

    // In a note with none
    _ = main.open(plan)
    let page = main.editor, other = page.properties
    window.makeFirstResponder(page.textView)
    let was = page.textView.string
    page.textView.addProperty(nil)
    spin()
    check(page.textView.string.hasPrefix("---\n---\n# Garden") && window.firstResponder === other.view.editor, "the first one")
    (window.firstResponder as! NSTextView).doCommand(by: escape)
    check(page.textView.string == was && window.firstResponder === page.textView, "given up")
    page.textView.addProperty(nil)
    other.view.editor.insertText("court", replacementRange: other.view.editor.selectedRange())
    (window.firstResponder as! NSTextView).doCommand(by: enter)
    window.makeFirstResponder(page.textView)
    spin()
    check(page.textView.string.hasPrefix("---\ncourt:\n---\n# Garden") && window.firstResponder === page.textView, "added: \(page.textView.string.prefix(30))")
    other.view.move(to: .name(0))
    other.view.remove(0)
    check(page.textView.string == was, "with the last gone, so are its lines")

    // Written wrongly, and with nothing after it
    let odd = notes.appendingPathComponent("Odd.md")
    try Data("---\na: 1\nnot yaml\n---\nText\n".utf8).write(to: odd)
    _ = main.open(odd)
    spin()
    check(!main.editor.properties.isDrawn && main.editor.properties.view.superview == nil, "shown as written if it is not understood")
    let bare = notes.appendingPathComponent("Bare.md")
    try Data("---\na: 1\n---".utf8).write(to: bare)
    _ = main.open(bare)
    window.makeFirstResponder(main.editor.textView)
    main.editor.textView.insertText("x", replacementRange: main.editor.textView.selectedRange())
    spin()
    check(main.editor.textView.string == "---\na: 1\n---\nx", "typing goes on a line of its own: \(main.editor.textView.string)")

    // Two panes, narrow, and in Reedlight's colours
    ThemeStore.shared = ThemeStore(defaults: Session.defaults, bundled: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes"), imported: scratch.appendingPathComponent("Themes"))
    ThemeStore.shared.choose("Reedlight Night", dark: true)
    _ = main.open(file)
    main.panes.split(.right)
    spin()
    let twin = main.editor.properties
    twin.view.setItems(2, ["one", "two words", "three", "a much longer item than the others", "five"])
    spin()
    check(props.block == twin.block, "the same in both panes")
    window.appearance = NSAppearance(named: .darkAqua)
    snap("85-dark-narrow")
}
