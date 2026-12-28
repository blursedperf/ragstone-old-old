import AppKit

/// The Drawbridge's Properties slab, with the keyboard and the mouse.
func testPropertySlab() throws {
    let drawbridge = main.drawbridge, field = drawbridge.view.field
    func key(_ command: Selector) { _ = drawbridge.control(field, textView: PrivateTextView(), doCommandBy: command) }
    let down = #selector(NSResponder.moveDown(_:)), left = #selector(NSResponder.moveLeft(_:)), right = #selector(NSResponder.moveRight(_:)), tab = #selector(NSResponder.insertTab(_:)), escape = #selector(NSResponder.cancelOperation(_:))
    func choose(_ title: String) { drawbridge.select(drawbridge.titles.firstIndex(of: title) ?? -1, step: 1) }
    main.use(notes)
    wait(4) { main.indexer!.index.notes.count == 3 }
    main.toggleDrawbridge(nil)
    drawbridge.show(.properties)
    check(drawbridge.titles.isEmpty && Slab.properties.empty.hasPrefix("No note has properties"), "none yet: \(drawbridge.titles)")
    shot(field.window!, "170-none")
    drawbridge.close()

    try fm.createDirectory(at: notes.appendingPathComponent("Cases"), withIntermediateDirectories: true)
    for (name, court, year, topics, read, due) in [("Donoghue v Stevenson", "HL", "1932", "[duty, neighbour]", "true", "2026-12-28"), ("Wagon Mound", "PC", "1961", "[remoteness]", "false", "2026-03-01"),
                                                   ("Caparo v Dickman", "HL", "1990", "[duty]", "false", ""), ("Mabo v Queensland", "HCA", "1992", "[\"[[Tools]]\"]", "true", "")] {
        try Data("---\ncourt: \(court)\nyear: \(year)\ntopics: \(topics)\nread: \(read)\ndue: \(due)\n---\n# \(name)\n".utf8).write(to: notes.appendingPathComponent("Cases/\(name).md"))
    }
    main.filesChanged()
    wait(4) { main.indexer!.index.notes.count == 7 }
    _ = main.open(notes.appendingPathComponent("Cases/Wagon Mound.md"))
    main.toggleDrawbridge(nil)
    check(drawbridge.slab == .properties && drawbridge.titles == ["[Text  1]", "court", "[List  1]", "topics", "[Number  1]", "year", "[Checkbox  1]", "read", "[Date  1]", "due"], "by kind: \(drawbridge.titles)")

    // Into a property, a value and a note
    key(down); key(right)
    check(drawbridge.selected?.title == "court" && Array(drawbridge.titles.prefix(6)) == ["[Text  1]", "court", "HL", "HCA", "PC", "[List  1]"], "its values, the most used first: \(drawbridge.titles)")
    key(right)
    check(drawbridge.selected?.title == "HL" && drawbridge.selected?.detail == "2", "into them")
    key(right); key(right)
    check(drawbridge.selected?.title == "Caparo v Dickman" && drawbridge.selected?.indent == 2 && drawbridge.selected?.detail == "Cases", "into its notes: \(drawbridge.titles)")
    choose("due"); drawbridge.accept()
    check(drawbridge.selected?.title == "due" && drawbridge.titles.suffix(4) == ["due", Day("2026-03-01")!.name, Day("2026-12-28")!.name, "No value"], "days in words, and those with none: \(drawbridge.titles)")
    choose("read"); drawbridge.accept()
    check(drawbridge.titles.contains("Ticked") && drawbridge.titles.contains("Not ticked"), "ticks in words")
    choose("topics"); drawbridge.accept()
    check(drawbridge.titles.contains("Tools") && drawbridge.titles.contains("neighbour"), "links by name: \(drawbridge.titles)")
    choose("No value"); key(right)
    check(drawbridge.titles.suffix(2) == ["Caparo v Dickman", "Mabo v Queensland"], "the notes with none: \(drawbridge.titles)")
    choose("court")
    shot(field.window!, "171-open")
    choose("Caparo v Dickman"); key(left)
    check(drawbridge.selected?.title == "HL", "back to the value")
    key(left); key(left); key(left)
    check(drawbridge.selected?.title == "court" && !drawbridge.titles.contains("HL"), "back to the property, and closed")

    // What can be done with one
    key(tab)
    check(drawbridge.titles == ["[court]", "Show or Hide Its Values", "New Database Grouped by “court”"], "Tab: \(drawbridge.titles)")
    shot(field.window!, "172-more")
    drawbridge.accept()
    check(drawbridge.selected?.title == "court" && drawbridge.titles.contains("HL"), "shows them, back on the slab: \(drawbridge.titles)")
    key(tab); key(escape)
    check(drawbridge.selected?.title == "court", "Escape goes back")
    let menu = drawbridge.menu(for: 1)!
    check(menu.items.map(\.title) == ["Show or Hide Its Values", "New Database Grouped by “court”"], "the same in its menu")
    _ = menu.items[0].target?.perform(menu.items[0].action, with: menu.items[0])
    check(drawbridge.isOpen && !drawbridge.titles.contains("HL"), "hides them")
    key(tab); key(down); drawbridge.accept()
    let file = notes.appendingPathComponent("Cases/court.base")
    guard let base = main.content.database, main.content.file == file, !drawbridge.isOpen else { return check(false, "makes a database beside the open note: \(window.title)") }
    spin()
    check(base.result?.total == 4 && base.result?.groups.map { base.name(of: $0) } == ["HCA", "HL", "PC"], "grouped by it: \(base.result?.groups.map { base.name(of: $0) } ?? [])")
    snap("173-grouped")

    // A note, opened from its value
    drawbridge.open(over: window)
    choose("court"); drawbridge.accept(); choose("PC"); drawbridge.accept(); choose("Wagon Mound"); drawbridge.accept()
    check(main.content.file?.lastPathComponent == "Wagon Mound.md" && !drawbridge.isOpen, "opens the note")

    // A value changed in a note shows at once, and an odd name can be a file.
    _ = try main.setProperty("a/b: c", of: "Cases/Wagon Mound.md", to: .text("x"))
    main.makeDatabase(groupedBy: "a/b: c")
    spin()
    check(main.content.file?.lastPathComponent == "a b c.base" && main.content.database?.result?.total == 1, "a name files can't have: \(window.title)")

    // Many values, and as a sidebar
    for n in 0..<65 { try Data("---\ncourt: Court \(n)\n---\n".utf8).write(to: notes.appendingPathComponent("Cases/Many \(n).md")) }
    main.filesChanged()
    wait(6) { main.indexer!.index.notes.count == 72 }
    drawbridge.move(to: .left)
    drawbridge.open(over: window)
    spin()
    snap("174-sidebar")
    check(drawbridge.titles.contains("8 more: see them all in a new database"), "the rest are left to a database: \(drawbridge.titles.suffix(12))")
    drawbridge.close()
}
