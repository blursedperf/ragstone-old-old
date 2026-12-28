import AppKit

/// Tables in a note: drawn, typed in, moved about in, and changed.
func testTables() throws {
    let file = notes.appendingPathComponent("Beds.md")
    let start = "Above\n\n| Bed | Crop | Notes |\n|---|:-:|--:|\n| 1 | **Kale** and [[Tools\\|the tools]] | x |\n| 2 | Leeks | [[Nowhere]] |\n\nBelow\n"
    try Data(start.utf8).write(to: file)
    main.use(notes)
    _ = main.open(file)
    window.makeFirstResponder(view)
    spin()
    let tables = editor.tables
    wait(4) { tables.items.first?.view != nil }
    var item: TableCoordinator.Item { tables.items[0] }
    var table: TableView { item.view! }
    var cell: CellEditor { tables.editor }
    var text: String { view.string }
    typealias Cell = MarkdownTable.Cell
    func at(_ row: Int, _ column: Int) -> Bool { window.firstResponder === cell && table.editing == Cell(row: row, column: column) }
    func press(_ key: String, _ held: NSEvent.ModifierFlags = [], _ code: UInt16 = 0) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
        window.firstResponder!.keyDown(with: event)
        spin(0.02)
    }
    func type(_ s: String) { for c in s { (window.firstResponder as! NSTextView).insertText(String(c), replacementRange: (window.firstResponder as! NSTextView).selectedRange()) } }
    func command(_ selector: Selector) { (window.firstResponder as! NSTextView).doCommand(by: selector); spin(0.02) }
    let up = "\u{F700}", right = "\u{F703}"
    let tab = #selector(NSResponder.insertTab(_:)), back = #selector(NSResponder.insertBacktab(_:)), enter = #selector(NSResponder.insertNewline(_:))
    let goUp = #selector(NSResponder.moveUp(_:)), goDown = #selector(NSResponder.moveDown(_:)), goLeft = #selector(NSResponder.moveLeft(_:)), goRight = #selector(NSResponder.moveRight(_:))

    // Drawn
    check(tables.items.count == 1 && item.view?.superview === view && text == start, "drawn, with the note as it was: \(tables.items.count) \(tables.items.first?.view as Any) \(text == start)")
    func y(_ needle: String) -> CGFloat { layout.ensureLayout(for: view.textContainer!); return layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: (view.string as NSString).range(of: needle).location), effectiveRange: nil).minY + view.textContainerOrigin.y }
    check(table.frame.minY + table.grid.maxY < y("Below") && table.frame.minY + table.grid.minY > y("Above") + 15, "with the text round it")
    check(item.layout.text(Cell(row: 0, column: 1)).string.string == "Kale and the tools", "marks are hidden in cells: \(item.layout.text(Cell(row: 0, column: 1)).string.string)")
    snap("50-table")

    // Into it, and about in it
    view.setSelectedRange(NSRange(location: 6, length: 0))
    command(goDown)
    check(at(-1, 0), "↓ goes into the headings: \(String(describing: table.editing))")
    command(tab)
    command(goDown)
    check(at(0, 1) && cell.string == "**Kale** and [[Tools|the tools]]", "a cell shows its Markdown: \(cell.string)")
    snap("51-typing")
    command(back)
    check(at(0, 0), "⇧⇥ goes back")
    command(enter)
    check(at(1, 0), "↩ goes down")
    command(goUp)
    command(goUp)
    command(goUp)
    check(window.firstResponder === view && view.selectedRange().location == 6, "↑ out of the top: \(view.selectedRange())")
    view.setSelectedRange(NSRange(location: (text as NSString).range(of: "Below").location, length: 0))
    command(goLeft)
    command(goLeft)
    check(at(1, 2), "← goes into the last cell: \(String(describing: table.editing))")
    for _ in 0..<("[[Nowhere]]".count) { command(goLeft) }
    command(goLeft)
    check(at(1, 1) && cell.selectedRange().location == 5, "← past a cell's start")
    command(goRight)
    check(at(1, 2) && cell.selectedRange().location == 0, "→ past its end")

    // Typing
    type("Red ")
    check(text.contains("| 2   |               Leeks               | Red [[Nowhere]] |") && text.contains("| --- |"), "written at once, lined up: \(text)")
    check(cell.string == "Red [[Nowhere]]" && cell.selectedRange().location == 4, "the caret stays")
    type("a|b")
    check(text.contains("Red a\\|b[[Nowhere]] |") && item.found.table.rows.count == 2, "a pipe is only text")
    view.undoManager!.undo()
    spin()
    check(text == start && at(1, 2), "undone all together")
    view.undoManager!.redo()
    spin()
    check(text.contains("Red a\\|b[[Nowhere]]") && at(1, 2), "and done again")
    view.undoManager!.undo()
    spin()
    check(text == start, "back as it was")
    cell.setSelectedRange(NSRange(location: 0, length: 1))
    command(#selector(NSResponder.insertLineBreak(_:)))
    check(text.contains("| <br>[Nowhere]] |") && item.found.count == 4, "⇧↩ is a break in the cell: \(text)")
    view.undoManager!.undo()
    spin()
    cell.setSelectedRange(NSRange(location: 0, length: 11))
    cell.toggleBold(nil)
    check(text.contains("**[[Nowhere]]**"), "bold works in a cell")
    view.undoManager!.undo()
    spin()

    // Rows and columns
    command(tab)
    check(at(2, 0) && item.found.table.rows.count == 3, "⇥ past the end adds a row")
    command(enter)
    check(window.firstResponder === view && item.found.table.rows.count == 2 && view.selectedRange().location == (text as NSString).range(of: "\n\nBelow").location + 1, "↩ on an empty last row finishes: \(view.selectedRange())")
    command(goUp)
    check(at(1, 0), "↑ goes into the last row: \(String(describing: table.editing))")
    press(up, .option)
    check(at(0, 0) && item.found.table.rows.map { $0[0] } == ["2", "1"], "⌥↑ moves the row")
    press(right, .option)
    check(at(0, 1) && item.found.table.header == ["Crop", "Bed", "Notes"] && item.found.table.alignments == [.center, nil, .right], "⌥→ moves the column")
    press("\r", .option)
    check(at(1, 1) && item.found.table.rows[1] == ["", "", ""], "⌥↩ adds a row")
    press("\r", [.option, .shift])
    check(at(1, 2) && item.found.table.header.count == 4, "⇧⌥↩ adds a column")
    view.undoManager!.undo()
    spin()
    view.undoManager!.undo()
    spin()
    check(item.found.table.rows.count == 2 && item.found.table.header.count == 3 && at(0, 1), "undone one at a time")
    let menu = NSMenuItem()
    menu.tag = TableChange.sortUp.rawValue
    menu.action = #selector(EditorTextView.changeTable(_:))
    check(view.validateUserInterfaceItem(menu), "the menu is on in a table")
    view.changeTable(menu)
    check(item.found.table.rows.map { $0[1] } == ["1", "2"], "sorts by the column")

    // Blocks
    table.edit(Cell(row: 0, column: 0), .end)
    command(#selector(NSResponder.moveDownAndModifySelection(_:)))
    press(right, .shift)
    check(window.firstResponder === table && table.block == TableBlock(Cell(row: 0, column: 0), Cell(row: 1, column: 1)), "⇧ with the arrows chooses a block")
    snap("52-block")
    check(table.table.text(of: table.block!) == "**Kale** and [[Tools|the tools]]\t1\nLeeks\t2", "copied as cells")
    let whole = text
    press("\u{7F}", [], 51)
    check(item.found.table.rows == [["", "", "x"], ["", "", "[[Nowhere]]"]], "⌫ empties the cells: \(item.found.table.rows)")
    view.undoManager!.undo()
    spin()
    check(text == whole, "undone")
    table.edit(Cell(row: 1, column: 2), .end)
    check(table.pasteCells("a\tb\nc\td") && item.found.table.rows.count == 3 && item.found.table.header.count == 4 && table.block?.to == Cell(row: 2, column: 3), "pasted cells make the table larger")
    view.undoManager!.undo()
    spin()
    table.choose(TableBlock(Cell(row: 0, column: 0)))
    press("z")
    check(at(0, 0) && item.found.table.rows[0][0] == "z", "typing starts the cell again: \(item.found.table.rows[0])")
    view.undoManager!.undo()
    spin()

    // The mouse
    func point(_ row: Int, _ column: Int, _ x: CGFloat = 12) -> NSPoint { let box = table.box(item.layout.frame(Cell(row: row, column: column))); return table.convert(NSPoint(x: box.minX + x, y: box.midY), to: nil) }
    func mouse(_ kind: NSEvent.EventType, _ point: NSPoint, _ held: NSEvent.ModifierFlags = []) -> NSEvent { NSEvent.mouseEvent(with: kind, location: point, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
    func drag(_ from: NSPoint, _ to: NSPoint) {
        for event in [mouse(.leftMouseDragged, to), mouse(.leftMouseUp, to)] { NSApp.postEvent(event, atStart: false) }
        table.mouseDown(with: mouse(.leftMouseDown, from))
        spin(0.02)
    }
    var followed: NoteLink?
    let onFollow = view.onFollow
    view.onFollow = { followed = $0 }
    window.makeFirstResponder(view)
    table.mouseMoved(with: mouse(.mouseMoved, point(0, 0)))
    let linkAt = (0..<300).map { CGFloat($0) }.first { table.link(at: table.convert(point(0, 0, $0), from: nil), command: false) != nil }
    check(linkAt != nil, "a link in a cell")
    table.mouseDown(with: mouse(.leftMouseDown, point(0, 0, (linkAt ?? 0) + 3)))
    check(followed?.name == "Tools", "a click follows it: \(String(describing: followed))")
    view.onFollow = onFollow
    drag(point(1, 0, 40), point(1, 0, 40))
    check(at(1, 0), "a click types in the cell")
    drag(point(1, 0), point(0, 1))
    check(table.block == TableBlock(Cell(row: 1, column: 0), Cell(row: 0, column: 1)), "dragging chooses a block: \(String(describing: table.block))")
    table.hovered = Cell(row: 0, column: 0)
    snap("53-handles")
    func handle(_ row: Int) -> NSPoint { let p = table.box(item.layout.frame(Cell(row: row, column: 0))); return table.convert(NSPoint(x: p.minX, y: p.midY), to: nil) }
    let foot = table.convert(NSPoint(x: 20, y: table.grid.maxY - 2), to: nil)
    drag(handle(0), foot)
    check(item.found.table.rows.map { $0[1] } == ["2", "1"] && table.moving == nil, "a handle moves its row: \(item.found.table.rows)")
    table.hovered = Cell(row: 0, column: 0)
    NSApp.postEvent(mouse(.leftMouseUp, handle(0)), atStart: false)
    table.mouseDown(with: mouse(.leftMouseDown, handle(0)))
    check(table.block == TableBlock(Cell(row: 0, column: 0), Cell(row: 0, column: 2)), "a click on one chooses the row")
    table.hovered = Cell(row: 0, column: 0)
    table.mouseDown(with: mouse(.leftMouseDown, table.convert(NSPoint(x: 40, y: table.grid.maxY + 9), to: nil)))
    check(at(2, 2) || item.found.table.rows.count == 3, "+ adds a row")
    view.undoManager!.undo()
    spin()

    // Clicking out, with the mouse held down for a moment
    let below = (text as NSString).range(of: "Below").location
    table.edit(Cell(row: 1, column: 0), .end)
    layout.ensureLayout(for: view.textContainer!)
    let out = layout.boundingRect(forGlyphRange: NSRange(location: layout.glyphIndexForCharacter(at: below + 2), length: 1), in: view.textContainer!)
    let outAt = view.convert(NSPoint(x: out.minX + view.textContainerOrigin.x, y: out.midY + view.textContainerOrigin.y), to: nil)
    let release = Timer(timeInterval: 0.2, repeats: false) { _ in NSApp.postEvent(mouse(.leftMouseUp, outAt), atStart: false) }
    RunLoop.main.add(release, forMode: .common)
    window.makeFirstResponder(view)
    check(!view.showsCaret, "the note's caret is out of sight while it is behind the table")
    view.mouseDown(with: mouse(.leftMouseDown, outAt))
    check(window.firstResponder === view && view.selectedRange().location == below + 2, "a click below leaves the table: \(view.selectedRange()) \(below)")
    spin()
    check(window.firstResponder === view && view.showsCaret && table.editing == nil && cell.clipsToBounds && cell.frame.isEmpty && cell.insertionPointColor == .clear, "for good, with one caret")

    // Round it
    let kept = text
    window.makeFirstResponder(view)
    view.setSelectedRange(NSRange(location: (text as NSString).range(of: "Below").location - 1, length: 1))
    view.deleteBackward(nil)
    let joined = text
    check(joined.contains("|\nBelow"), "Below is now right under the table")
    view.deleteBackward(nil)
    spin()
    check(text == joined && window.firstResponder === cell, "⌫ under a table does not join on to it: \(text)")
    window.makeFirstResponder(view)
    view.setSelectedRange(NSRange(location: 2, length: 0))
    view.setSelectedRange(NSRange(location: 2, length: 30))
    check(NSMaxRange(view.selectedRange()) == NSMaxRange(item.found.range), "a selection takes all of a table")
    // Found in the text, it shows as text.
    view.setSelectedRange((text as NSString).range(of: "Leeks"))
    spin()
    check(item.isRaw && item.view == nil && shown("Leeks").hasPrefix("|"), "shown as text when something is found in it")
    snap("54-found")
    view.setSelectedRange(NSRange(location: 0, length: 0))
    spin()
    check(!item.isRaw && item.view != nil, "and drawn again after")

    // Written by hand
    view.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
    type("\n| a | b |\n| - | - |")
    spin()
    check(tables.items.count == 2 && tables.items[1].isRaw && window.firstResponder === view, "a table typed as text stays text")
    type("\n")
    spin()
    check(!tables.items[1].isRaw && tables.items[1].view != nil, "until the line after it")
    view.undoManager!.undo()
    spin()

    // A new one, and deleting it
    window.makeFirstResponder(view)
    view.setSelectedRange(NSRange(location: 5, length: 0))
    spin()
    view.insertTable(nil)
    spin()
    check(tables.items.count >= 2 && at(-1, 0) && text.hasPrefix("Above\n\n|     |     |     |\n| --- | --- | --- |\n"), "a new table: \(text)")
    type("New")
    check(text.contains("\n| New |     |     |\n"), "typed in at once")
    menu.tag = TableChange.deleteTable.rawValue
    view.changeTable(menu)
    spin()
    check(text.hasPrefix("Above\n\n| ") && !text.contains("New") && tables.items.count == 1, "deleted: \(text)")

    // The same note in two panes, saving, and a narrow pane
    check(editor.save() && disk(file) == text && !kept.isEmpty, "saves")
    main.panes.split(.right)
    spin()
    let other = main.editor
    check(other !== editor && other.tables.items.count == tables.items.count, "in both panes")
    let first = other.tables.items[0]
    other.tables.edit(first, Cell(row: 0, column: 1), .end)
    (window.firstResponder as! NSTextView).insertText("7", replacementRange: NSRange(location: NSNotFound, length: 0))
    spin()
    check(item.found.table == other.tables.items[0].found.table && view.string == other.textView.string && item.found.table.rows[0][1].hasSuffix("7"), "typing in one shows in the other")
    snap("55-two-panes")
    main.panes.merge()
    main.panes.show(main.panes.allTabs.first { $0.editor === editor } ?? main.panes.allTabs[0])

    // Wide, in a quote, at both ends of a note, and in Reedlight's colours
    let long = "word " + String(repeating: "longer ", count: 12)
    let wide = "| A | B |\n|-|-|\n| \(long)| \(long)|\n\n> | Quoted | Table |\n> |-|-|\n> | 1 | 2 |\n\n|" + (1...14).map { "Column\($0)" }.joined(separator: "|") + "|\n|" + String(repeating: "-|", count: 14) + "\n|" + String(repeating: "Averylongwordhere|", count: 14)
    let ends = notes.appendingPathComponent("Ends.md")
    try Data(wide.utf8).write(to: ends)
    ThemeStore.shared = ThemeStore(defaults: Session.defaults, bundled: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes"), imported: scratch.appendingPathComponent("Themes"))
    ThemeStore.shared.choose("Reedlight Night", dark: true)
    ThemeStore.shared.choose("Reedlight Day", dark: false)
    _ = main.open(ends)
    let page = main.editor.tables
    window.makeFirstResponder(main.editor.textView)
    wait(4) { page.items.count == 3 && at2(page, -1, 0) && page.items[2].view != nil }
    check(page.items.count == 3 && at2(page, -1, 0), "a table that starts a note")
    check(page.items[0].layout.width <= page.items[0].layout.available && page.items[2].view!.mostOffset > 0, "fits if it can, and scrolls if not")
    snap("56-wide")
    page.edit(page.items[2], Cell(row: 0, column: 13), .end)
    check(page.items[2].view!.offset == page.items[2].view!.mostOffset, "shows the cell typed in")
    snap("57-scrolled")
    (window.firstResponder as! NSTextView).doCommand(by: goDown)
    check(main.editor.textView.string == wide + "\n" && window.firstResponder === main.editor.textView, "↓ out of the end makes a line")
    page.edit(page.items[0], Cell(row: -1, column: 0), .start)
    (window.firstResponder as! NSTextView).doCommand(by: goUp)
    check(main.editor.textView.string.hasPrefix("\n| A") && main.editor.textView.selectedRange().location == 0, "↑ out of the start too")
    window.appearance = NSAppearance(named: .darkAqua)
    spin()
    snap("58-dark")

    // A long one is quick
    let rows = (1...800).map { "| \($0) | Name \($0) | **\($0 * 7)** | text here |" }.joined(separator: "\n")
    let large = notes.appendingPathComponent("Large.md")
    try Data(("| N | Name | Sum | Text |\n|-|-|-|-|\n" + rows + "\n\nEnd\n").utf8).write(to: large)
    var began = Date()
    _ = main.open(large)
    spin()
    let opened = Date().timeIntervalSince(began)
    main.editor.tables.edit(main.editor.tables.items[0], Cell(row: 400, column: 1), .end)
    began = Date()
    for _ in 0..<20 { (window.firstResponder as! NSTextView).insertText("x", replacementRange: (window.firstResponder as! NSTextView).selectedRange()) }
    let each = Date().timeIntervalSince(began) / 20
    print("tables: 800 rows open in \(opened) seconds, each key \(each) seconds")
    check(opened < 4 && each < 0.25, "a large table is quick")
}

private func at2(_ tables: TableCoordinator, _ row: Int, _ column: Int) -> Bool { tables.items.first?.view?.editing == MarkdownTable.Cell(row: row, column: column) }
