import AppKit

/// Databases in a note, embedded and written there.
func testNoteBases() throws {
    try fm.createDirectory(at: notes.appendingPathComponent("Law"), withIntermediateDirectories: true)
    for (name, court, status) in [("Mabo", "HCA", "to do"), ("Cole", "HCA", "done"), ("Caparo", "HL", "to do")] {
        try Data("---\ncourt: \(court)\nstatus: \(status)\n---\n# \(name)\n".utf8).write(to: notes.appendingPathComponent("Law/\(name).md"))
    }
    let base = notes.appendingPathComponent("Law/Cases.base"), note = notes.appendingPathComponent("Law/Reading.md")
    try Data("filters: file.hasProperty(\"court\")\nviews:\n  - type: table\n    name: All\n    order: [file.name, note.court, note.status]\n  - type: kanban\n    name: Board\n    groupBy: {property: note.status, direction: ASC}\n".utf8).write(to: base)
    let block = "```base\nfilters: court == \"HCA\"\nviews:\n  - type: table\n    name: Mine\n    order: [file.name, note.court]\n```"
    let written = "# Reading\nAbove\n![[Cases.base]]\nBetween\n\n" + block + "\nBelow\n"
    try Data(written.utf8).write(to: note)
    main.use(notes)
    wait(4) { main.indexer!.index.notes.count == 7 }
    _ = main.open(note)
    let all = editor.databases
    window.makeFirstResponder(view)
    wait(4) { all.items.count == 2 && all.items.allSatisfy { $0.database.result != nil && $0.database.grid.grid != nil } }
    spin(0.1)
    guard all.items.count == 2 else { return check(false, "two databases: \(all.items.count)") }
    var one: NoteDatabases.Item { all.items[0] }
    var two: NoteDatabases.Item { all.items[1] }
    var text: String { view.string }
    func names(_ item: NoteDatabases.Item) -> [String] { item.database.grid.grid!.lines.indices.compactMap { item.database.grid.grid!.row($0)?.name } }
    func press(_ key: String, _ held: NSEvent.ModifierFlags = []) {
        window.firstResponder!.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)!)
        spin()
    }
    func command(_ selector: Selector) { (window.firstResponder as! NSTextView).doCommand(by: selector); spin() }
    func pick(_ menu: NSMenu, _ title: String) {
        guard let item = menu.items.first(where: { $0.title == title }) as? WorkItem else { return check(false, "\(title) is in the menu: \(menu.items.map(\.title))") }
        _ = item.target?.perform(item.action)
        spin(0.1)
    }
    func line(_ needle: String) -> String { (text as NSString).substring(with: (text as NSString).lineRange(for: view.selectedRange())) }
    /// Neither lies over the text round it.
    func checkPlaces(_ when: String) {
        spin(0.1)
        layout.ensureLayout(for: view.textContainer!)
        func box(_ needle: String) -> NSRect { layout.lineFragmentUsedRect(forGlyphAt: layout.glyphIndexForCharacter(at: (text as NSString).range(of: needle).location), effectiveRange: nil).offsetBy(dx: 0, dy: view.textContainerOrigin.y) }
        let cards = all.items.filter { !$0.card.isHidden }.map(\.card.frame)
        for (name, words) in [("Above", box("Above")), ("Between", box("Between")), ("Below", box("Below"))] { check(!cards.contains { $0.minY < words.maxY && $0.maxY > words.minY }, "\(name) can be seen \(when): \(words) \(cards)") }
        check(all.items.allSatisfy { $0.card.isHidden || abs($0.card.frame.height - $0.database.height) < 1 }, "each is as high as it should be \(when)")
    }
    let up = #selector(NSResponder.moveUp(_:)), down = #selector(NSResponder.moveDown(_:)), upKey = "\u{F700}", downKey = "\u{F701}"

    check(names(one) == ["Caparo", "Cole", "Mabo"] && names(two) == ["Cole", "Mabo"], "each shows its notes: \(names(one)) \(names(two))")
    check(one.card.superview === view && !one.card.isHidden && one.database.bar.button("open") != nil && two.database.bar.button("open") == nil, "drawn in the note")
    checkPlaces("at first")
    snap("140-in-note")

    // In and out with the arrows
    caret("Above")
    command(down)
    check(PlannerStops.focused(in: one.database.bar)?.key == "filter", "↓ from the line above goes to its bar")
    press(upKey)
    check(window.firstResponder === view && line("").hasPrefix("Above"), "↑ from the bar goes back: \(line(""))")
    command(down)
    press(downKey)
    check(window.firstResponder === one.database.grid, "↓ to the table")
    for _ in 0..<3 { press(downKey) }
    check(window.firstResponder === view && line("").hasPrefix("Between"), "↓ from the last row goes to the line below: \(line(""))")
    command(up)
    check(window.firstResponder === one.database.grid && one.database.grid.place.line == 2, "↑ goes to the last row")
    let before = text
    press("\u{F706}")
    press("Q", .control)
    check(text == before, "keys that nothing takes are not typed in the note")
    window.makeFirstResponder(view)

    // Typing in a cell, and a change to a file's view
    one.database.grid.go(to: .init(line: 0, column: 1))
    window.makeFirstResponder(one.database.grid)
    press("\r")
    (window.firstResponder as! NSTextView).insertText("HCA", replacementRange: NSRange(location: 0, length: 2))
    command(#selector(NSResponder.insertNewline(_:)))
    check(disk(notes.appendingPathComponent("Law/Caparo.md")).contains("court: HCA") && names(two) == ["Caparo", "Cole", "Mabo"], "a cell changes its note, and the other database follows: \(names(two))")
    one.database.undo(nil)
    spin()
    one.database.changeView { $0.tests = ([.test("court == \"HL\"")], false) }
    check(names(one) == ["Caparo"] && disk(base).contains("HL") && text == before, "a file's view is saved in the file")
    checkPlaces("with fewer rows")
    one.database.undo(nil)
    spin()

    // The one written in the note
    two.database.bar.sort.performClick(nil)
    checkPlaces("with a drop-down open")
    check(two.database.panel.map { two.database.view.bounds.contains($0.frame) } == true, "a drop-down has room")
    snap("141-panel")
    two.database.closePanel()
    window.makeFirstResponder(two.database.grid)
    let kept = two.database
    kept.changeView { $0.sorts = [.init(property: "file.name", isDown: true)] }
    spin()
    check(text.contains("direction: DESC") && text.hasSuffix("```\nBelow\n") && text.hasPrefix("# Reading\nAbove\n![[Cases.base]]\nBetween\n\n```base\n"), "a block's is saved in the note: \(text)")
    check(two.database === kept && window.firstResponder === kept.grid && names(two) == ["Mabo", "Cole"], "which stays as it was, with the keyboard: \(names(two))")
    _ = editor.save()
    check(disk(note).contains("direction: DESC"), "and on disk")
    kept.undo(nil)
    spin()
    check(!text.contains("DESC") && names(two) == ["Cole", "Mabo"], "undone")
    window.makeFirstResponder(view)

    // As text
    (two.database.bar.button("text"))?.performClick(nil)
    spin(0.1)
    check(two.isRaw && two.card.isHidden && window.firstResponder === view && line("").hasPrefix("filters:"), "shows how it is written: \(line(""))")
    snap("142-text")
    let spot = (text as NSString).range(of: "\"HCA\"")
    view.insertText("\"HL\"", replacementRange: spot)
    spin()
    check(two.isRaw, "and stays so while it is typed in")
    caret("Below")
    spin(0.1)
    check(!two.isRaw && !two.card.isHidden && names(two) == ["Caparo"], "then shows what it says now: \(names(two))")
    checkPlaces("after typing")
    view.undoManager?.undo()
    spin(0.1)
    check(text.contains("court == \"HCA\"") && names(two) == ["Cole", "Mabo"], "the note's undo: \(names(two))")

    // Text round it
    view.setSelectedRange(NSRange(location: (text as NSString).range(of: "Between").location, length: 0))
    window.makeFirstResponder(view)
    command(#selector(NSResponder.deleteBackward(_:)))
    check(text.contains("![[Cases.base]]\nBetween") && window.firstResponder === one.database.grid, "⌫ after it goes into it")
    window.makeFirstResponder(view)
    view.setSelectedRange(NSRange(location: (text as NSString).range(of: "Cases.base").location, length: 0))
    spin()
    check(line("").hasPrefix("Between"), "the caret can't be left behind it: \(line(""))")

    // A view by name, a file that is not there, and YAML that can't be read
    view.insertText("![[Cases.base#board]]\n\n![[Gone.base]]\n\n```base\nviews: [\n```\n\nEnd ", replacementRange: view.selectedRange())
    caret("End")
    spin(0.2)
    check(all.items.count == 4, "two more: \(all.items.count)")
    if all.items.count == 4 {
        let board = all.items[1].database, broken = all.items[2].database
        view.scrollRangeToVisible((text as NSString).range(of: "views: ["))
        wait(3) { broken.view.isHiddenOrHasHiddenAncestor == false }
        view.scroll(NSPoint(x: 0, y: 200))
        wait(3) { board.board.groups.count == 3 }
        check(board.current.name == "Board" && board.board.groups.count == 3, "a view by its name: \(board.current.name) \(board.board.groups.count)")
        check(broken.isUnread && broken.problem?.contains("can't be read") == true && broken.height < 90 && broken.bar.note.isEmpty, "says what is wrong: \(broken.problem ?? "-")")
        checkPlaces("with a board")
        snap("143-more")
        view.scrollRangeToVisible((text as NSString).range(of: "End "))
        spin(0.1)
        snap("144-more")
    }
    editor.reload(written)

    // From the / menu
    view.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
    window.makeFirstResponder(view)
    main.embedDatabase(named: "To brief")
    spin(0.3)
    check(text.hasSuffix("Below\n\n![[To brief.base]]\n") && disk(notes.appendingPathComponent("Law/To brief.base")).contains("file.inFolder(\"Law\")"), "a new one beside the note: \(text.suffix(40))")
    check(all.items.count == 3 && PlannerStops.focused(in: all.items[2].database.bar)?.key == "filter", "with the keyboard on Filter: \(all.items.count)")
    check(names(all.items[2]).contains("Reading"), "showing the notes in its folder: \(names(all.items[2]))")
    press(downKey)
    for _ in 0..<5 { press(downKey) }
    check(window.firstResponder === view, "and out below it")
    editor.insertDatabase(nil as String?)
    spin(0.2)
    check(all.items.count == 4 && text.contains("```base\nfilters:"), "and one written in the note: \(text.suffix(120))")
    snap("145-new")

    // Scrolling, ⌘N, dark
    check(!one.database.grid.scroll.hasMore(up: true) && !one.database.grid.scroll.hasMore(up: false) && one.database.grid.scroll.isInNote, "a short table leaves scrolling to the note")
    window.appearance = NSAppearance(named: .darkAqua)
    view.scroll(.zero)
    spin(0.2)
    checkPlaces("in the dark")
    snap("146-dark")
    one.database.bar.button("open")?.performClick(nil)
    spin(0.1)
    check(main.content.database?.url.lastPathComponent == "Cases.base", "Open shows it in a tab")
    main.content.database?.changeView { $0.sorts = [.init(property: "file.name", isDown: true)] }
    _ = main.open(note)
    spin(0.2)
    check(names(one) == ["Mabo", "Cole", "Caparo"], "changed in its tab, it changes in the note: \(names(one))")
    try fm.removeItem(at: base)
    wait(5) { all.items.count == 3 }
    check(all.items.count == 3, "one whose file goes is no longer drawn")
}
