import AppKit

/// A database shown as a kanban board.
func testBoard() throws {
    let work = [("Read Mabo", "status: to do\ntopics: [land, history]\ndone: false\ndue: 2027-01-05"), ("Essay plan", "status: doing\ntopics: [land]\ndone: true"), ("Write essay", "status: to do\ntopics: []"),
                ("Old notes", "status: archived\nhidden: true"), ("Loose idea", "topics: [history]")]
    try fm.createDirectory(at: notes.appendingPathComponent("Work"), withIntermediateDirectories: true)
    for (name, properties) in work { try Data("---\n\(properties)\n---\n# \(name)\n".utf8).write(to: notes.appendingPathComponent("Work/\(name).md")) }
    try Data("views:\n  - type: table\n    name: Work\n    filters:\n      and:\n        - file.inFolder(\"Work\")\n        - hidden != true\n    order: [file.name, note.status, note.due, note.topics, note.done]\n".utf8).write(to: notes.appendingPathComponent("Work/Work.base"))
    main.use(notes)
    wait(4) { main.indexer!.index.notes.count >= 8 }
    let file = notes.appendingPathComponent("Work/Work.base")
    _ = main.open(file)
    guard let base = main.content.database else { return check(false, "a database in a tab") }
    let board = base.board
    func text(_ name: String) -> String { disk(notes.appendingPathComponent("Work/\(name).md")) }
    func shown() -> [String] { zip(board.groups, board.columns).map { group, column in base.columnName(group) + ": " + column.cards.cards.map(\.row.name).joined(separator: ", ") } }
    func pick(_ menu: NSMenu, _ title: String) {
        guard let item = menu.items.first(where: { $0.title == title }) as? WorkItem else { return check(false, "\(title) is in the menu: \(menu.items.map(\.title))") }
        _ = item.target?.perform(item.action)
        spin(0.05)
    }
    func press(_ key: String, _ held: NSEvent.ModifierFlags = []) {
        window.firstResponder!.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)!)
        spin(0.05)
    }
    let up = "\u{F700}", down = "\u{F701}", left = "\u{F702}", right = "\u{F703}"
    wait(4) { base.result?.groups.first?.rows.count == 4 }
    window.makeFirstResponder(base.grid)

    // The layout, by status
    pick(base.layoutMenu(), "Kanban")
    check(shown() == ["archived: ", "doing: Essay plan", "to do: Read Mabo, Write essay", "No status: Loose idea"], "a column for each status, and for one that only a hidden note has: \(shown())")
    check(disk(file).contains("type: kanban") && disk(file).contains("property: note.status"), "saved: \(disk(file))")
    check(window.firstResponder === board && base.grid.scroll.isHidden && !board.scroll.isHidden, "the board has the keyboard")
    snap("130-board")

    // Keys
    check(board.card?.row.name == "Essay plan", "on the first card: \(board.card?.row.name ?? "-")")
    press(right)
    check(board.card?.row.name == "Read Mabo", "→ to the next column")
    press(down)
    check(board.card?.row.name == "Write essay", "↓ to the next card")
    press(left, .option)
    check(text("Write essay").contains("status: doing\n") && board.card?.row.name == "Write essay" && board.place.column == 1, "⌥← moves it, and the keyboard follows: \(shown())")
    press(left, .option)
    check(text("Write essay").contains("status: archived\n") && board.place.column == 0, "to an empty column")
    press(left, .option)
    check(text("Write essay").contains("status: archived\n"), "and no further")
    base.undo(nil)
    base.undo(nil)
    spin(0.05)
    check(text("Write essay") == "---\nstatus: to do\ntopics: []\n---\n# Write essay\n", "both undone: \(text("Write essay"))")
    _ = board.go(to: "Work/Read Mabo.md")
    pick(board.menu(board.place), "Move to no status")
    check(!text("Read Mabo").contains("status") && shown().last == "No status: Loose idea, Read Mabo", "moved to none: \(shown())")
    base.undo(nil)
    spin(0.05)
    check(text("Read Mabo").contains("status: to do\n"), "undone")
    _ = board.go(to: "Work/Essay plan.md")
    press(up)
    check(PlannerStops.focused(in: base.bar) != nil, "↑ from the top to the bar")
    press(down)
    check(window.firstResponder === board, "↓ back to it")

    // The mouse
    func mouse(_ kind: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
        NSEvent.mouseEvent(with: kind, location: board.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    func box(_ name: String) -> NSRect {
        for column in board.columns { if let card = column.cards.cards.first(where: { $0.row.name == name }) { return board.convert(card.frame, from: column.cards) } }
        return .zero
    }
    func drag(_ from: NSPoint, _ to: NSPoint?) {
        if let to { NSApp.postEvent(mouse(.leftMouseDragged, to), atStart: false) }
        NSApp.postEvent(mouse(.leftMouseUp, to ?? from), atStart: false)
        board.mouseDown(with: mouse(.leftMouseDown, from))
        spin(0.05)
    }
    let card = box("Read Mabo"), corner = NSPoint(x: card.maxX - 4, y: card.maxY - 4)
    check(board.pointer(at: corner, command: false) == .openHand && board.pointer(at: NSPoint(x: card.minX + 20, y: card.minY + 16), command: false) == .pointingHand, "pointers")
    check(board.hitTest(board.superview!.convert(corner, from: board)) === board, "the board takes the clicks")
    drag(corner, NSPoint(x: board.columns[1].frame.midX, y: 200))
    check(shown()[1] == "doing: Essay plan, Read Mabo" && text("Read Mabo").contains("status: doing\n") && !base.isHeld, "a card dragged to a column: \(shown())")
    check(board.columns.allSatisfy { !$0.isTarget && $0.cards.carried == nil } && board.carried.superview == nil, "and nothing left behind")
    drag(corner, NSPoint(x: corner.x + 1, y: corner.y))
    check(main.content.database === base, "a click on a card only chooses it")

    // A list: the card is in each of its columns
    pick(base.groupMenu(), "topics")
    check(shown() == ["history: Loose idea, Read Mabo", "land: Essay plan, Read Mabo", "No topics: Write essay"], "by a list: \(shown())")
    _ = board.go(to: "Work/Essay plan.md")
    press(left, .option)
    check(shown()[0].contains("Essay plan") && !shown()[1].contains("Essay plan") && board.place.column == 0, "swaps that item: \(shown()) \(text("Essay plan"))")
    pick(base.groupMenu(), "Folder")
    check(!base.canMoveCards && board.menu(board.place).items.count == 2, "a folder's cards stay put")
    pick(base.groupMenu(), "No columns")
    check(board.columns.isEmpty && disk(file).contains("type: kanban"), "asks for a property")
    snap("131-none")
    pick(base.groupMenu(), "status")

    // Narrow, dark, and back to the table
    window.setContentSize(NSSize(width: 560, height: 500))
    window.appearance = NSAppearance(named: .darkAqua)
    spin(0.1)
    board.go(to: .init(column: 3, card: 0))
    spin(0.05)
    check(board.visibleRect.contains(board.columns[board.place.column].frame.insetBy(dx: 2, dy: 2)), "scrolls to the card's column")
    snap("132-narrow")
    press("\r")
    check(main.content.file?.pathExtension == "md", "↩ opens the note")
    _ = main.open(file)
    pick(base.layoutMenu(), "Table")
    check(base.board.scroll.isHidden && base.grid.grid!.lines.contains(.group(0)) && window.firstResponder !== board, "a table again, still grouped")

    // Speed, with many notes
    let many = (0..<10_000).map { n in
        var row = DataRow("Many/Note \(n).md")
        row.properties = ["status": .text("Status \(n % 9)"), "about": .text(String(repeating: "a longer value ", count: n % 12))]
        return row
    }
    var view = DatabaseView(name: "Many")
    view.show(as: .kanban, by: "note.status")
    let groups = DatabaseResult(Database(), view, many).groups
    // The best of three, because the other parts run at the same time.
    let took = (0..<3).map { _ in ContinuousClock().measure { board.show(groups, [("note.about", "about")], lines: 1) { row, _ in row.properties["about"] ?? .none } } }.min()!
    print("board: 10,000 notes laid out in \(took)")
    check(took < .milliseconds(500) && board.columns.map(\.cards.cards.count).reduce(0, +) == BoardView.mostCards, "quick enough, and no more than it can show")
}
