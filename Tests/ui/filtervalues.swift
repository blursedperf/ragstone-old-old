import AppKit

/// Choosing a test after its value was typed, and the values that are offered.
func testFilterValues(_ base: DatabaseController, stop: (String) -> PlannerStop?, pick: (NSMenu, String) -> Void, type: (String) -> Void, names: () -> [String]) throws {
    let was = base.current
    base.bar.filter.performClick(nil)
    (stop("add") as? PlannerButton)?.performClick(nil)
    guard let panel = base.panel as? FilterPanel, stop("value:1") is PlannerField else { return check(false, "a second filter") }
    var field: PlannerField { stop("value:1") as! PlannerField }
    var offered: [String] { field.suggestions?.list?.rows.map(\.title) ?? [] }
    func command(_ selector: Selector) { (window.firstResponder as! NSTextView).doCommand(by: selector); spin() }
    let enter = #selector(NSResponder.insertNewline(_:)), down = #selector(NSResponder.moveDown(_:)), escape = #selector(NSResponder.cancelOperation(_:))

    window.makeFirstResponder(field)
    spin()
    check(offered == ["HCA", "HL", "PC"], "a value box offers what the notes have: \(offered)")
    snap("119-values")
    type("hca")
    spin()
    check(offered == ["HCA"], "those that match what is typed: \(offered)")
    // Before what was typed is saved, and after.
    pick(panel.wayMenu(1), "is")
    check(names() == ["Col", "Mab"] && field.stringValue == "hca", "“is” keeps the value typed before it: \(names()) \(base.current.tests.list)")
    pick(panel.wayMenu(1), "is not")
    check(names() == ["Cap", "Don", "Wag"], "is not: \(names())")
    pick(panel.wayMenu(1), "is")
    spin()
    command(down)
    command(down)
    command(enter)
    check(field.stringValue == "HL" && names() == ["Cap", "Don"] && PlannerStops.focused(in: panel) === field, "↓ and ↩ choose one: \(field.stringValue) \(names())")
    check(offered.isEmpty, "and the list stays closed")
    command(down)
    command(down)
    command(escape)
    check(base.panel === panel && offered.isEmpty, "⎋ in the list closes only that")
    command(escape)
    check(base.panel == nil, "and then the drop-down")

    // Numbers and dates have values too.
    for (property, value, found) in [("year", "1932", ["Don"]), ("due", "28 Dec 2026", ["Don"])] {
        base.changeView { $0.tests = ([$0.tests.list[0], .test(property == "year" ? "note[\"year\"] == 1" : "note[\"due\"] < date(\"2020-01-01\")")], false) }
        base.bar.filter.performClick(nil)
        if property == "due" { pick((base.panel as! FilterPanel).wayMenu(1), "is on") }
        window.makeFirstResponder(field)
        spin()
        guard let row = offered.firstIndex(of: value) else { check(false, "\(property) is offered: \(offered)"); continue }
        for _ in 0...row { command(down) }
        command(enter)
        check(names() == found && field.stringValue == value, "\(property) \(value): \(names()) \(field.stringValue)")
        base.closePanel()
    }
    base.changeView { $0 = was }
}
