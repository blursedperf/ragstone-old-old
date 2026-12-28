import AppKit

func testSlabs() throws {
    let drawbridge = main.drawbridge, field = drawbridge.view.field
    func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
    func key(_ command: Selector) { _ = drawbridge.control(field, textView: PrivateTextView(), doCommandBy: command) }
    let down = #selector(NSResponder.moveDown(_:)), up = #selector(NSResponder.moveUp(_:)), left = #selector(NSResponder.moveLeft(_:))
    let right = #selector(NSResponder.moveRight(_:)), escape = #selector(NSResponder.cancelOperation(_:))
    func number(_ n: Int, _ code: UInt16) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil,
                         characters: "\(n)", charactersIgnoringModifiers: "\(n)", isARepeat: false, keyCode: code)!
    }
    try fm.createDirectory(at: file("Empty"), withIntermediateDirectories: true)
    try Data("# One\nto [[Tools]] and [[Nowhere]]\n## Sub\ns\n# Two\nt\n".utf8).write(to: file("Projects/Plan.md"))
    main.use(notes)
    main.usage.use(folder: "none")
    main.usage.use(folder: notes.path)
    wait(4) { main.indexer!.index.notes.count == 4 }
    for path in ["Projects/Garden/Beds.md", "Projects/Tools.md", "Projects/Plan.md"] { _ = main.open(file(path)) }

    // Coffer
    main.toggleDrawbridge(nil)
    drawbridge.show(.coffer)
    check(drawbridge.titles == ["Notes", "Recent", "[Files]", "Empty", "Projects", "Garden plan"], "coffer: \(drawbridge.titles)")
    check(drawbridge.selected == nil, "nothing chosen at first")
    key(down); key(down)
    check(drawbridge.selected?.title == "Recent" && drawbridge.selected?.detail == "2", "into the list")
    key(right)
    check(drawbridge.titles.prefix(4) == ["Notes", "Recent", "Tools", "Beds"] && drawbridge.selected?.title == "Recent", "opens: \(drawbridge.titles)")
    key(right); key(left)
    check(drawbridge.selected?.title == "Recent", "back to what holds it")
    key(left)
    check(drawbridge.titles.count == 6, "closes")
    for _ in 0..<2 { key(down) }
    key(right); key(right); key(right)
    check(drawbridge.titles.suffix(6) == ["Projects", "Garden", "Beds", "Plan", "Tools", "Garden plan"] && drawbridge.selected?.indent == 1 && drawbridge.selected?.detail == "1", "folders in folders: \(drawbridge.titles)")
    key(left); key(left)
    check(drawbridge.selected?.title == "Projects" && drawbridge.selected?.detail == "3", "counts everything inside")
    shot(field.window!, "15-coffer")
    key(down); key(right)
    key(escape)
    check(drawbridge.isOpen && drawbridge.selected == nil, "Escape leaves the list")
    key(down); key(up)
    check(drawbridge.selected == nil, "so does up from the first")
    key(escape)
    check(!drawbridge.isOpen, "then closes")

    // Pins
    main.togglePin(nil)
    main.toggleDrawbridge(nil)
    check(drawbridge.titles.prefix(3) == ["Notes", "[Pinned]", "Plan"] && drawbridge.titles.contains("Beds"), "pinned, and folders stay open: \(drawbridge.titles)")

    // Changing slabs
    key(right)
    check(drawbridge.slab == .outline, "right goes to the next")
    for _ in 1..<Slab.allCases.count { key(right) }
    check(drawbridge.slab == .coffer, "and round the end")
    check(field.window!.performKeyEquivalent(with: number(2, 19)) && drawbridge.slab == .outline, "Command-2")
    drawbridge.type("x")
    check(field.window!.performKeyEquivalent(with: number(2, 19)) && field.stringValue.isEmpty, "a slab clears the search")

    // Outline
    check(drawbridge.titles == ["[Headings in Plan]", "One", "Sub", "Two", "[Links]", "Links from this note"], "outline: \(drawbridge.titles)")
    key(down); key(#selector(NSResponder.moveBackward(_:)))
    key(#selector(NSResponder.moveToEndOfParagraph(_:)))
    let text = main.editor.textView
    check(text.string == "# Two\nt\n\n# One\nto [[Tools]] and [[Nowhere]]\n## Sub\ns\n" && drawbridge.selected?.title == "One", "moves a section: \(text.string)")
    spin() // Each key press is its own step to undo.
    key(#selector(NSResponder.moveWordRight(_:)))
    check(text.string.contains("\n## One\n") && text.string.contains("\n### Sub\n") && drawbridge.selected?.title == "One", "changes its level")
    shot(field.window!, "16-outline")
    text.undoManager!.undo()
    spin()
    check(text.string.contains("\n# One\n") && text.string.hasPrefix("# Two"), "undone one at a time: \(text.string)")
    drawbridge.refresh()
    drawbridge.accept()
    check(!drawbridge.isOpen && (text.string as NSString).substring(from: text.selectedRange().location).hasPrefix("# One"), "goes to it")

    // Links
    check(main.editor.save(), "saves")
    wait(4) { main.indexer!.index.links(from: "Projects/Plan.md").count == 2 }
    drawbridge.open(over: window)
    for _ in 0..<4 { key(down) }
    drawbridge.accept()
    check(drawbridge.titles == ["[Links from Plan]", "Tools", "Nowhere"], "links out: \(drawbridge.titles)")
    key(escape)
    check(drawbridge.titles.first == "[Headings in Plan]", "back to the slab")
    drawbridge.close()
    _ = main.open(file("Projects/Tools.md"))
    drawbridge.open(over: window)
    for _ in 0..<2 { key(down) }
    drawbridge.accept()
    check(drawbridge.titles == ["[Links to Tools]", "Garden plan", "Plan"] && drawbridge.selected?.excerpt?.text.hasPrefix("See the tool list") == true, "links in: \(drawbridge.titles) \(String(describing: drawbridge.selected?.excerpt))")
    drawbridge.close()
    main.tabs.newTab()
    drawbridge.open(over: window)
    check(drawbridge.titles.isEmpty, "no note, no outline")
    drawbridge.show(.coffer)
    drawbridge.close()
    check(main.panes.saveAll(), "saves")

    // Choosing a slab leaves the others where they are.
    let row = SlabTabs()
    row.frame = NSRect(x: 0, y: 0, width: 900, height: SlabTabs.height)
    let places = Slab.allCases.map { slab -> [CGFloat] in
        row.show(slab)
        row.layoutSubtreeIfNeeded()
        return row.arrangedSubviews.map { $0.frame.minX.rounded() }
    }
    check(Set(places).count == 1, "the slabs' tabs stay put: \(places)")
}
