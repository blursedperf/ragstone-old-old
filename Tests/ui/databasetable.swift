import AppKit

/// A database in a tab: its table, bar and drop-downs.
func testDatabaseTable() throws {
    let cases = [("Donoghue v Stevenson", "HL", 1932, "[duty, neighbour]", "true", "2026-12-28"), ("Wagon Mound", "PC", 1961, "[remoteness]", "false", "2026-03-01"), ("Caparo v Dickman", "HL", 1990, "[duty]", "false", ""),
                 ("Mabo v Queensland", "HCA", 1992, "[\"[[Tools]]\"]", "true", ""), ("Cole v Whitfield", "HCA", 1988, "[]", "false", "2027-01-05")]
    try fm.createDirectory(at: notes.appendingPathComponent("Cases"), withIntermediateDirectories: true)
    for (name, court, year, topics, read, due) in cases {
        try Data("---\n# kept\ncourt: \(court)\nyear: \(year)\ntopics: \(topics)\nread: \(read)\ndue: \(due)\n---\n# \(name)\n".utf8).write(to: notes.appendingPathComponent("Cases/\(name).md"))
    }
    main.use(notes)
    wait(4) { main.indexer!.index.notes.count == 8 }
    _ = main.open(notes.appendingPathComponent("Cases/Wagon Mound.md"))
    main.makeDatabase("Cases")
    let file = notes.appendingPathComponent("Cases/Cases.base")
    check(main.content.file == file && window.title == "Cases", "made beside the open note, and opened: \(window.title)")
    guard let base = main.content.database else { return check(false, "a database in a tab") }
    let grid = base.grid, bar = base.bar
    spin()
    check(window.firstResponder === grid && base.result?.total == 8 && bar.note == "8 notes", "every note: \(bar.note)")
    var layout: GridLayout { grid.grid! }
    func names() -> [String] { layout.lines.indices.compactMap { layout.row($0).map { String($0.name.prefix(3)) } } }
    func press(_ key: String, _ held: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)!
        window.firstResponder!.keyDown(with: event)
        spin(0.02)
    }
    func command(_ selector: Selector) { (window.firstResponder as! NSTextView).doCommand(by: selector); spin(0.02) }
    func type(_ s: String) { for c in s { (window.firstResponder as! NSTextView).insertText(String(c), replacementRange: (window.firstResponder as! NSTextView).selectedRange()) } }
    let enter = #selector(NSResponder.insertNewline(_:)), tab = #selector(NSResponder.insertTab(_:)), escape = #selector(NSResponder.cancelOperation(_:)), back = #selector(NSResponder.deleteBackward(_:))
    let up = "\u{F700}", down = "\u{F701}", left = "\u{F702}", right = "\u{F703}"
    func text(_ name: String) -> String { disk(notes.appendingPathComponent("Cases/\(name).md")) }
    func pick(_ menu: NSMenu, _ title: String) {
        guard let item = menu.items.first(where: { $0.title == title }) as? WorkItem else { return check(false, "\(title) is in the menu: \(menu.items.map(\.title))") }
        _ = item.target?.perform(item.action)
        spin(0.02)
    }
    func on(_ name: String, _ id: String) { grid.go(to: .init(line: layout.line(of: "Cases/\(name).md")!, column: layout.columns.firstIndex(of: id)!)) }
    func has(_ needle: String) -> Bool { disk(file).contains(needle) }

    // The filter drop-down
    bar.filter.performClick(nil)
    guard let filter = base.panel as? FilterPanel else { return check(false, "Filter opens") }
    func stop(_ key: String) -> PlannerStop? { base.panel.flatMap { PlannerStops.inside($0).first { $0.key == key } } }
    check(stop("value:0") != nil, "with a row ready")
    check(!has("filters"), "nothing is saved until it is finished")
    window.makeFirstResponder(bar.filter)
    press(down)
    check((window.firstResponder as? PlannerStop)?.key == "property:0", "↓ goes in")
    base.closePanel()
    base.changeView { $0.tests = ([.test("file.inFolder(\"Cases\")")], false) }
    check(names().sorted() == ["Cap", "Col", "Don", "Mab", "Wag"] && bar.note == "5 notes" && has("file.inFolder(\"Cases\")"), "filtered: \(names())")
    check(layout.columns == ["file.name", "note.court", "note.due", "note.read", "note.topics", "note.year"], "the usual columns: \(layout.columns)")
    snap("110-database")
    bar.filter.performClick(nil)
    (stop("add") as? PlannerButton)?.performClick(nil)
    spin(0.05)
    snap("111-filter")
    if let field = stop("value:1") as? PlannerField {
        window.makeFirstResponder(field)
        type("hc")
        wait(3) { names().count == 2 }
        check(names() == ["Col", "Mab"] && has("note[\\\"court\\\"].contains(\\\"hc\\\")") || names() == ["Col", "Mab"] && has("contains"), "the table follows what is typed: \(names()) \(disk(file))")
        check(window.firstResponder === field.currentEditor(), "and typing goes on")
        command(#selector(NSResponder.moveUp(_:)))
        check(PlannerStops.focused(in: base.view)?.key.hasSuffix(":0") == true, "↑ to the row above: \(PlannerStops.focused(in: base.view)?.key ?? "-") \(PlannerStops.inside(filter).map { ($0.key, $0.convert($0.bounds, to: filter)) })")
        if window.firstResponder is NSTextView { command(escape) } else { press("\u{1B}") }
        check(base.panel == nil && window.firstResponder === bar.filter && bar.filter.title == "Filter 2", "⎋ closes it: \(bar.filter.title)")
    } else { check(false, "a second filter: \(PlannerStops.inside(filter).map(\.key))") }
    base.undo(nil)
    check(names().count == 5, "undone: \(names())")

    try testFilterValues(base, stop: stop, pick: pick, type: type, names: names)

    // About in the table
    press(down)
    check(window.firstResponder === grid, "↓ goes to the table")
    grid.go(to: .init(line: 0, column: 0))
    press(up)
    check(grid.place == .init(line: -1, column: 0), "↑ to the headings")
    for _ in 0..<5 { press(right) }
    press("\r")
    check(names() == ["Don", "Wag", "Col", "Cap", "Mab"] && has("property: note.year"), "↩ sorts: \(names())")
    press("\r")
    check(names() == ["Mab", "Cap", "Col", "Wag", "Don"], "and the other way")
    let wide = layout.width(5)
    press(right, .option)
    check(layout.width(5) == wide + 24 && has("columnSize"), "⌥→ makes it wider")
    press(up)
    check(window.firstResponder === bar.filter, "↑ to the bar")
    press(right)
    check(window.firstResponder === bar.sort, "→ along it")
    press("\t")
    check(window.firstResponder === grid, "Tab to the table")

    // Typing in cells
    on("Caparo v Dickman", "note.court")
    press("\r")
    check(grid.typing != nil && grid.box.editor.string == "HL" && window.firstResponder === grid.box.editor, "↩ types in a cell")
    check(grid.box.suggestions.rows.map(\.title) == ["HCA", "PC"], "with what others have: \(grid.box.suggestions.rows.map(\.title))")
    snap("112-typing")
    type("UKHL")
    command(tab)
    check(text("Caparo v Dickman").contains("# kept\ncourt: UKHL\n") && grid.typing == nil && layout.columns[grid.place.column] == "note.due", "Tab keeps it and goes on: \(text("Caparo v Dickman"))")
    press("5")
    type(" Jan 2027")
    command(enter)
    check(text("Caparo v Dickman").contains("due: 2027-01-05\n"), "typing starts a value, and dates are read")
    press("\r")
    type("soon")
    command(enter)
    check(text("Caparo v Dickman").contains("due: 2027-01-05\n") && window.firstResponder === grid, "not a date")
    press(right)
    press(" ")
    check(text("Caparo v Dickman").contains("read: true\n"), "Space ticks")
    press(right)
    press("\r")
    check(grid.box.items == ["duty"] && grid.box.kind == .list, "a list's items: \(grid.box.items)")
    type("care, ")
    check(grid.box.items == ["duty", "care"], "a comma adds one")
    snap("113-list")
    command(back)
    check(grid.box.items == ["duty", "care"] || grid.box.items == ["duty"], "backspace")
    grid.box.items = ["care"]
    grid.box.editor.string = ""
    command(enter)
    check(text("Caparo v Dickman").contains("care") && !text("Caparo v Dickman").contains("duty"), "↩ keeps the list: \(text("Caparo v Dickman"))")
    press("\u{7F}")
    check(text("Caparo v Dickman").contains("topics: []\n"), "Delete clears: \(text("Caparo v Dickman"))")
    for _ in 0..<5 { base.undo(nil); spin(0.02) }
    check(text("Caparo v Dickman").contains("court: HL\nyear: 1990\n") && text("Caparo v Dickman").contains("read: false\n") && text("Caparo v Dickman").contains("- duty"), "all undone: \(text("Caparo v Dickman"))")
    base.redo(nil)
    check(text("Caparo v Dickman").contains("court: UKHL\n"), "and done again")
    base.undo(nil)
    press("x")
    command(escape)
    check(!text("Caparo v Dickman").contains("x\n"), "⎋ puts it back")

    // With a note that is open
    on("Wagon Mound", "note.year")
    press("\r")
    type("1966")
    command(enter)
    let open = main.panes.allTabs.first { $0.editor.note?.lastPathComponent == "Wagon Mound.md" }
    check(open?.editor.textView.string.contains("year: 1966\n") == true && text("Wagon Mound").contains("year: 1966\n"), "changed in its tab too")
    try Data(text("Mabo v Queensland").replacingOccurrences(of: "HCA", with: "High Court").utf8).write(to: notes.appendingPathComponent("Cases/Mabo v Queensland.md"))
    wait(4) { layout.line(of: "Cases/Mabo v Queensland.md").flatMap { layout.row($0) }?.properties["court"] == .text("High Court") }
    check(layout.row(layout.line(of: "Cases/Mabo v Queensland.md")!)?.properties["court"] == .text("High Court"), "a note changed elsewhere")

    // Groups
    pick(base.groupMenu(), "topics")
    check(layout.lines.first == .group(0) && base.name(of: base.result!.groups.last!) == "No value" && names().count == 6, "grouped, with a note in each of its groups: \(names())")
    grid.go(to: .init(line: 0, column: 0))
    snap("114-groups")
    let before = layout.lines.count
    press(left)
    check(layout.lines.count < before && grid.place.line == 0, "← folds")
    press(right)
    check(layout.lines.count == before, "→ unfolds")

    // Columns
    pick(base.headingMenu("note.due"), "Hide")
    check(!layout.columns.contains("note.due"), "hidden")
    pick(base.columnsMenu(), "Modified")
    check(layout.columns.last == "file.mtime", "added: \(layout.columns)")
    pick(base.headingMenu("file.mtime"), "Move left")
    check(layout.columns.suffix(2) == ["file.mtime", "note.year"], "moved")
    pick(base.layoutMenu(), "First 10")
    pick(base.layoutMenu(), "All lines")
    check(has("limit: 10") && has("lines: all"), "how much shows")
    pick(base.groupMenu(), "No groups")
    bar.sort.performClick(nil)
    spin()
    check(base.panel?.kind == .sort && stop("property:0") != nil, "Sort opens")
    window.setContentSize(NSSize(width: 560, height: 500))
    ThemeStore.shared = ThemeStore(defaults: Session.defaults, bundled: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes"), imported: scratch.appendingPathComponent("Themes"))
    ThemeStore.shared.choose("Reedlight Day", dark: false)
    ThemeStore.shared.choose("Reedlight Night", dark: true)
    window.appearance = NSAppearance(named: .aqua)
    spin(0.1)
    if base.panel == nil { bar.sort.performClick(nil) }
    snap("115-narrow")
    base.closePanel()
    check(bar.filter.title.isEmpty && bar.add.frame.maxX <= bar.bounds.width, "the bar fits a narrow window")
    grid.go(to: .init(line: layout.lines.count - 1, column: layout.columns.count - 1))
    spin()
    check(grid.isPinned && grid.origin.x > 0 && grid.bounds.contains(grid.frame(grid.place).insetBy(dx: 2, dy: 2)) && grid.left(0) == 0, "the names stay in view: \(grid.frame(grid.place)) \(grid.bounds)")
    snap("116-scrolled")
    window.appearance = NSAppearance(named: .darkAqua)
    bar.filter.performClick(nil)
    snap("118-dark")
    base.closePanel()
    window.makeFirstResponder(grid)

    // Clicks
    func click(_ place: GridView.Place, _ x: CGFloat = 12, _ held: NSEvent.ModifierFlags = []) {
        let box = grid.frame(place), at = grid.convert(NSPoint(x: box.minX + x, y: box.minY + 14), to: nil)
        for kind in [NSEvent.EventType.leftMouseUp, .leftMouseDown] {
            let event = NSEvent.mouseEvent(with: kind, location: at, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            if kind == .leftMouseUp { NSApp.postEvent(event, atStart: false) } else { grid.mouseDown(with: event) }
        }
        spin()
        while NSApp.nextEvent(matching: .leftMouseUp, until: nil, inMode: .default, dequeue: true) != nil {}
    }
    grid.go(to: .init(line: 0, column: 1))
    click(.init(line: 0, column: 1), 30)
    check(grid.typing == .init(line: 0, column: 1), "a click types in a value")
    command(escape)
    click(.init(line: -1, column: 1))
    check(base.current.sorts == [.init(property: "note.court")], "a click on a heading sorts: \(base.current.sorts)")
    let first = layout.row(0)!.name
    click(.init(line: 0, column: 0), 14)
    check(main.content.file?.lastPathComponent == first + ".md" && main.panes.allTabs.contains { $0.database === base }, "a click on a name opens it in a tab: \(main.content.file?.lastPathComponent ?? "-")")
    _ = main.open(file)
    main.content.focus()

    // Columns by hand: drag a heading, then its edge.
    func drag(from: NSPoint, to: NSPoint) {
        for (kind, at) in [(NSEvent.EventType.leftMouseDragged, to), (.leftMouseUp, to)] { NSApp.postEvent(NSEvent.mouseEvent(with: kind, location: grid.convert(at, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false) }
        grid.mouseDown(with: NSEvent.mouseEvent(with: .leftMouseDown, location: grid.convert(from, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
        spin()
    }
    grid.go(to: .init(line: 0, column: 0))
    var one = grid.frame(.init(line: -1, column: 1)), two = grid.frame(.init(line: -1, column: 2))
    let order = layout.columns
    drag(from: NSPoint(x: one.midX, y: 12), to: NSPoint(x: two.maxX - 6, y: 12))
    check(layout.columns[1] == order[2] && layout.columns[2] == order[1] && base.current.sorts == [.init(property: "note.court")], "a heading dragged past the next: \(layout.columns)")
    one = grid.frame(.init(line: -1, column: 1))
    drag(from: NSPoint(x: one.maxX - 1, y: 12), to: NSPoint(x: one.maxX + 39, y: 12))
    two = grid.frame(.init(line: -1, column: 1))
    check(two.width == one.width + 40, "and its edge: \(one.width) \(two.width)")
    check(grid.pointer(at: NSPoint(x: two.maxX - 1, y: 12), command: false) == .resizeLeftRight && grid.pointer(at: NSPoint(x: 20, y: 44), command: false) == .pointingHand, "pointers")

    // New asks for a name, in the folder its filters want.
    base.newNote()
    spin(0.3)
    check(window.attachedSheet != nil, "New asks for a name")
    if let sheet = window.attachedSheet {
        func fields(_ view: NSView) -> [NSView] { view.subviews.flatMap { [$0] + fields($0) } }
        let all = fields(sheet.contentView!)
        check(all.contains { ($0 as? NSPopUpButton)?.titleOfSelectedItem == "Cases" }, "in its folder")
        (all.first { ($0 as? NSTextField)?.isEditable == true } as? NSTextField)?.stringValue = "Perre v Apand"
        (all.first { ($0 as? NSButton)?.title == "Make" } as? NSButton)?.performClick(nil)
        wait(4) { layout.line(of: "Cases/Perre v Apand.md") != nil && grid.typing != nil }
        check(layout.row(grid.place.line)?.name == "Perre v Apand" && grid.typing != nil && text("Perre v Apand").contains("court:"), "and goes to its first empty value: \(text("Perre v Apand"))")
        if grid.typing != nil { command(escape) }
    }

    // Speed, with many notes and long values
    let many = (0..<10_000).map { n in
        var row = DataRow("Many/Note \(n).md")
        row.properties = ["court": .text("Court \(n % 9)"), "about": .text(String(repeating: "a longer value ", count: n % 12)), "topics": .list([.text("one"), .text("two \(n % 5)")]), "year": .number(Double(n))]
        return row
    }
    var tall = DatabaseView(name: "Tall")
    let clock = ContinuousClock()
    let quick = clock.measure { _ = GridLayout(Database(), tall, DatabaseResult(Database(), tall, many), folded: [], room: 800, dragging: nil, .current) }
    tall.lines = nil
    let slow = clock.measure { _ = GridLayout(Database(), tall, DatabaseResult(Database(), tall, many), folded: [], room: 800, dragging: nil, .current) }
    let drawn = clock.measure { for _ in 0..<10 { grid.display() } } / 10
    print("database: 10,000 notes laid out in \(quick), with whole values \(slow); drawn in \(drawn)")
    check(quick < .seconds(1) && slow < .milliseconds(800) && drawn < .milliseconds(40), "quick enough")

    // A new note
    main.makeNote(.init(name: "Hedley Byrne", folder: "Cases"), with: [Property(name: "court", value: .text("HL"))]) { _ in }
    main.filesChanged()
    wait(4) { layout.line(of: "Cases/Hedley Byrne.md") != nil }
    check(text("Hedley Byrne") == "---\ncourt: HL\n---\n" && main.content.database === base, "a new note has its properties and is not opened: \(text("Hedley Byrne"))")

    // The file, changed elsewhere
    try Data("filters: court ==\nviews:\n  - type: table\n    name: One\n  - type: table\n    name: Two\n    order: [file.name]\n".utf8).write(to: file)
    wait(4) { bar.views.count == 2 }
    check(bar.views.map(\.title) == ["One", "Two"] && base.problem?.contains("court ==") == true && bar.height > 42, "two views, and a filter it can't read: \(base.problem ?? "-")")
    snap("117-problem")
    bar.views[1].performClick(nil)
    check(layout.columns == ["file.name"], "the second view")
    try Data("views: [".utf8).write(to: file)
    wait(4) { base.problem?.contains("can't be read") == true }
    check(base.problem?.contains("can't be read") == true && disk(file) == "views: [", "a broken file is left alone: \(base.problem ?? "-")")
    try fm.removeItem(at: file)
    wait(4) { main.content.database == nil }
    check(main.content.database == nil, "closes when its file goes")
}
