import AppKit

/// Menus and drop-downs in the theme's colours.
func testMenus() throws {
    ThemeStore.shared = ThemeStore(defaults: Session.defaults, bundled: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes"), imported: scratch.appendingPathComponent("Themes"))
    let cases = notes.appendingPathComponent("Cases")
    try fm.createDirectory(at: cases, withIntermediateDirectories: true)
    try Data("---\ncourt: HCA\nyear: 1992\n---\n# Mabo\n".utf8).write(to: cases.appendingPathComponent("Mabo.md"))
    try Data("---\ncourt: UKHL\nyear: 1932\n---\n# Donoghue\n".utf8).write(to: cases.appendingPathComponent("Donoghue.md"))
    let base = notes.appendingPathComponent("Cases.base")
    try Data("filters: file.folder == \"Cases\"\nviews:\n  - type: table\n    name: All\n    order: [file.name, court, year]\n".utf8).write(to: base)
    main.use(notes)
    wait(4) { main.indexer!.index.paths.contains("Cases/Mabo.md") }

    func shot(_ list: MenuList, _ name: String) {
        spin(0.15)
        let content = list.window!.contentView!, rep = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
        content.cacheDisplay(in: content.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: scratch.appendingPathComponent(name + ".png"))
    }
    func key(_ key: String, _ held: NSEvent.ModifierFlags = []) -> Bool {
        OpenMenu.current!.press(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)!)
    }
    let down = "\u{F701}", up = "\u{F700}", right = "\u{F703}", left = "\u{F702}"
    func click(_ view: NSView, _ point: NSPoint, _ type: NSEvent.EventType = .rightMouseDown, _ held: NSEvent.ModifierFlags = []) {
        window.sendEvent(NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
    }
    var titles: [String] { OpenMenu.current?.list.items.map { $0.isSeparatorItem ? "-" : $0.title } ?? [] }
    var chosen: String? { OpenMenu.current.flatMap { menu in menu.list.chosen.map { menu.list.items[$0].title } } }

    // A right click in a note
    _ = main.open(plan)
    let view = main.editor.textView
    window.makeFirstResponder(view)
    view.setSelectedRange(NSRange(location: 0, length: 0))
    spin()
    click(view, NSPoint(x: view.bounds.midX, y: 60))
    check(titles == ["Cut", "Copy", "Paste", "-", "Select All", "-", "Embed File…"], "a note's menu: \(titles)")
    check(view.selectedRange().location > 0, "the caret goes to the click")
    guard let menu = OpenMenu.current else { return }
    check(menu.window === window && menu.list.window?.canBecomeKey == false, "the keyboard stays with the note")
    check(!menu.list.canChoose(0) && MenuList.keys(menu.list.items[4]) == "⌘A", "nothing to cut, and shortcuts are shown: \(MenuList.keys(menu.list.items[4]))")
    _ = key(up)
    check(chosen == "Embed File…", "up goes to the end: \(chosen ?? "-")")
    _ = key("s")
    check(chosen == "Select All", "typing finds one")
    shot(menu.list, "150-note-menu")
    _ = key("\r")
    check(OpenMenu.current == nil && view.selectedRange().length == view.string.utf16.count, "Return does it and closes")
    click(view, NSPoint(x: view.bounds.midX, y: 60), .leftMouseDown, .control)
    check(OpenMenu.current != nil && view.selectedRange().length > 0, "⌃ and a click opens one too, and leaves what is selected")
    check(key("\u{1B}") && OpenMenu.current == nil, "Escape closes it")
    click(view, NSPoint(x: view.bounds.midX, y: 60))
    check(!key("q", .command) && OpenMenu.current == nil, "a key with ⌘ goes on to what it is for")

    // A tab, and a table of notes
    func find<T: NSView>(_ type: T.Type, in root: NSView? = nil) -> [T] { let root = root ?? window.contentView!; return root.subviews.flatMap { ($0 as? T).map { [$0] } ?? find(type, in: $0) } }
    click(find(TabItemView.self)[0], NSPoint(x: 20, y: 10))
    check(titles.contains("Split Right"), "a tab's menu: \(titles)")
    _ = main.open(base)
    spin(0.3)
    check(OpenMenu.current != nil, "stays open while other things happen")
    OpenMenu.current?.close()
    let table = main.content.database!, grid = table.grid
    wait(3) { grid.grid?.row(0) != nil }
    let heading = grid.frame(.init(line: -1, column: 1))
    click(grid, NSPoint(x: heading.midX, y: heading.midY))
    check(titles.contains("Filter by") && chosen == nil, "a heading's menu: \(titles)")
    _ = key("f")
    check(key(right) && titles.first == "HCA" && chosen == "HCA", "→ goes into an inner menu: \(titles)")
    let both = OpenMenu.current!.lists
    let (outer, inner) = (both[0].window!.frame, both[1].window!.frame)
    check(inner.minX >= outer.maxX - 4 || inner.maxX <= outer.minX + 4, "which is beside it: \(outer) \(inner) \(window.frame) \(String(describing: window.screen?.visibleFrame))")
    shot(both[0], "151-heading-menu")
    shot(both[1], "152-inner-menu")
    _ = key(left)
    check(OpenMenu.current?.lists.count == 1 && chosen == "Filter by", "← comes back")
    _ = key(right)
    _ = key(down)
    check(chosen == "UKHL", "the next one")
    _ = key("\r")
    spin(0.1)
    check(table.current.filters?.tests.isEmpty == false, "chosen from the inner menu")

    // The mouse
    func over(_ list: MenuList, _ title: String, _ type: NSEvent.EventType) -> NSEvent {
        let box = list.frame(of: list.items.firstIndex { $0.title == title }!)
        return NSEvent.mouseEvent(with: type, location: list.convert(NSPoint(x: box.midX, y: box.midY), to: nil), modifierFlags: [], timestamp: 0, windowNumber: list.window!.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    click(grid, NSPoint(x: heading.midX, y: heading.midY))
    let first = OpenMenu.current!.list
    first.mouseMoved(with: over(first, "Filter by", .mouseMoved))
    check(chosen == "Filter by", "follows the pointer: \(chosen ?? "-")")
    wait(2) { OpenMenu.current?.lists.count == 2 }
    check(OpenMenu.current?.lists.count == 2, "resting there opens the inner menu")
    first.mouseMoved(with: over(first, "Hide", .mouseMoved))
    wait(2) { OpenMenu.current?.lists.count == 1 }
    check(OpenMenu.current?.lists.count == 1 && chosen == "Hide", "and going on closes it")
    first.mouseUp(with: over(first, "Hide", .leftMouseUp))
    spin(0.2)
    check(OpenMenu.current == nil && grid.grid?.columns == ["file.name", "note.year"], "a click does it: \(grid.grid?.columns ?? [])")

    // A drop-down from the bar
    table.bar.layoutButton.performClick(nil)
    check(titles.contains("Lines in a cell") && chosen == "Table", "starts on the ticked one: \(chosen ?? "-")")
    let list = OpenMenu.current!.list
    check(!list.canChoose(list.items.firstIndex { $0.title == "Lines in a cell" }!), "a heading can't be chosen")
    shot(list, "153-layout-light")
    let rows = list.accessibilityChildren() as! [NSAccessibilityElement]
    check(rows.first?.accessibilityLabel() == "Table, ticked" && rows[1].accessibilityPerformPress(), "VoiceOver can read and press them")
    check(table.current.layout == .kanban && OpenMenu.current == nil, "which does it")
    table.show(as: .table)
    for (name, look, isDark) in [("walnut", NSAppearance.Name.aqua, true), ("night", .darkAqua, false)] {
        ThemeStore.shared.choose("Reedlight Day", dark: false)
        ThemeStore.shared.choose("Reedlight Night", dark: true)
        ThemeStore.shared[.darkDrawbridgeInLight] = isDark
        window.appearance = NSAppearance(named: look)
        spin()
        table.bar.layoutButton.performClick(nil)
        shot(OpenMenu.current!.list, "154-layout-\(name)")
        OpenMenu.current?.close()
    }
    window.appearance = nil

    // Where it goes
    let screen = NSRect(x: 0, y: 0, width: 1000, height: 800), size = NSSize(width: 200, height: 300)
    func place(_ x: CGFloat, _ y: CGFloat, inner: Bool = false) -> NSRect { OpenMenu.frame(size, beside: NSRect(x: x, y: y, width: 80, height: 24), isInner: inner, on: screen) }
    check(place(100, 700).maxY == 697 && place(100, 100).minY == 127, "below, or above if there is no room")
    check(place(950, 700).maxX == 994 && place(800, 700, inner: true).maxX <= 802, "never off the side")
    check(OpenMenu.frame(NSSize(width: 200, height: 3000), beside: NSRect(x: 0, y: 400, width: 80, height: 24), isInner: false, on: screen).height < 400, "a long one scrolls")

    // Suggestions share the look.
    _ = main.open(plan)
    window.makeFirstResponder(main.editor.textView)
    main.editor.textView.setSelectedRange(NSRange(location: main.editor.textView.string.utf16.count, length: 0))
    main.editor.textView.insertText("\n/", replacementRange: main.editor.textView.selectedRange())
    spin(0.2)
    let slash = window.childWindows?.compactMap { $0 as? PopupPanel }.first
    check(slash != nil, "the / menu is in the same panel")
    if let content = slash?.contentView {
        let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
        content.cacheDisplay(in: content.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: scratch.appendingPathComponent("155-slash.png"))
    }
}
