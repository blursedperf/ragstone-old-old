import AppKit

/// How the mouse's pointer looks over each kind of thing.
func testPointer() throws {
    let file = notes.appendingPathComponent("Pointer.md")
    try Data("---\ntitle: One\ntags: [a]\ndone: false\n---\nSome text with a [[Garden plan]] link\n\n- [ ] Buy compost\n\n| A | B |\n| --- | --- |\n| one | [[Garden plan]] |\n\nEnd\n".utf8).write(to: file)
    main.use(notes)
    _ = main.open(file)
    window.makeFirstResponder(view)
    view.setSelectedRange(NSRange(location: view.string.utf16.count, length: 0))
    spin()
    wait(3) { view.subviews.contains { $0 is TableView } }
    spin(0.3) // The box and the table settle.
    layout.ensureLayout(for: view.textContainer!)
    func at(_ point: NSPoint, _ inside: NSView, command: Bool = false) -> NSCursor? { Pointer.at(inside.convert(point, to: nil), in: inside.window!, command: command) }
    func middle(_ inside: NSView) -> NSCursor? { at(NSPoint(x: inside.bounds.midX, y: inside.bounds.midY), inside) }
    func over(_ needle: String, _ shift: Int = 0, command: Bool = false) -> NSCursor? {
        let c = (view.string as NSString).range(of: needle).location + shift
        let box = layout.boundingRect(forGlyphRange: NSRange(location: layout.glyphIndexForCharacter(at: c), length: 1), in: view.textContainer!)
        return at(NSPoint(x: box.midX + view.textContainerOrigin.x, y: box.midY + view.textContainerOrigin.y), view, command: command)
    }
    let hand = NSCursor.pointingHand, bar = NSCursor.iBeam, arrow = NSCursor.arrow

    // The note
    check(over("Some") == bar && over("Garden plan") == hand && over("[ ] Buy", 1) == hand && over("compost") == bar, "text, a link and a box")

    // Properties
    let box = editor.properties.view, rows = box.layout.rows
    func mid(_ r: NSRect) -> NSPoint { NSPoint(x: r.midX, y: r.midY) }
    check(at(mid(rows[0].field), box) == bar && at(mid(rows[0].name), box) == bar && at(mid(rows[0].icon), box) == hand && at(mid(rows[1].chips[0].cross), box) == hand, "properties: fields and icons")
    check(at(mid(rows[2].value), box) == hand && at(mid(box.layout.add), box) == hand && at(mid(box.layout.yaml), box) == hand, "properties: a check box and buttons")

    // A table
    let table = view.subviews.compactMap { $0 as? TableView }.first!, cells = table.item.layout
    func cell(_ row: Int, _ column: Int) -> NSPoint { let f = cells.frame(TableView.Cell(row: row, column: column)); return NSPoint(x: f.minX + TableView.gutter.left + 16, y: f.midY + TableView.gutter.top) }
    check(at(cell(0, 0), table) == bar && at(cell(0, 1), table) == hand, "a cell, and a link in one: \([at(cell(0, 0), table) == bar, at(cell(0, 1), table) == hand]) \(table.frame) \(table.hovered as Any)")
    table.hovered = TableView.Cell(row: 0, column: 0)
    let grid = table.grid
    check(at(NSPoint(x: grid.minX - 1, y: cell(0, 0).y), table) == .openHand && at(NSPoint(x: grid.midX, y: grid.maxY + 9), table) == hand, "a handle, and a place to add a row")

    // Round the note
    func find<T: NSView>(_ type: T.Type, in root: NSView? = nil) -> [T] { let root = root ?? window.contentView!; return root.subviews.flatMap { ($0 as? T).map { [$0] } ?? find(type, in: $0) } }
    check(middle(find(TabItemView.self)[0]) == hand && middle(find(DrawbridgeButton.self)[0]) == hand, "a tab and the Drawbridge's button")
    let bottom = find(BottomBar.self)[0]
    check(middle(bottom) == arrow && middle(find(NSButton.self, in: bottom)[0]) == hand, "the bottom bar and a button in it")
    main.panes.split(.right)
    spin()
    check(middle(find(DividerView.self)[0]) == .resizeLeftRight, "between panes")
    let frame = window.contentView!.superview!
    check(Pointer.at(NSPoint(x: 1, y: frame.bounds.midY), in: window) == nil, "the window's edge is left to the system")

    // The Drawbridge
    main.toggleDrawbridge(nil)
    spin()
    let list = main.drawbridge.view.table
    let clickable = (0..<list.numberOfRows).filter { list.canClick($0) }
    check(!clickable.isEmpty && clickable.allSatisfy { at(mid(list.rect(ofRow: $0)), list) == hand || !list.visibleRect.contains(mid(list.rect(ofRow: $0))) }, "results")
    check(middle(main.drawbridge.view.field) == bar, "its search box")
    main.drawbridge.close()

    // The planner
    main.openPlanner(nil)
    spin()
    find(MiniCalendar.self)[0].scrollToVisible(find(MiniCalendar.self)[0].bounds)
    spin()
    let calendar = find(MiniCalendar.self)[0], add = find(PlannerFieldBox.self)[0], button = find(PlannerButton.self).first { $0.isEnabled && !$0.isHiddenOrHasHiddenAncestor }!
    for (one, wanted) in [(calendar, hand), (add, bar), (button, hand)] as [(NSView, NSCursor)] {
        one.scrollToVisible(one.bounds)
        spin()
        let place = one.convert(NSPoint(x: one.bounds.midX, y: one.bounds.midY), to: nil)
        check(middle(one) == wanted, "the planner: \(type(of: one)) \(one.frame) \(one.visibleRect) under \(String(describing: frame.hitTest(place)))")
    }
}
