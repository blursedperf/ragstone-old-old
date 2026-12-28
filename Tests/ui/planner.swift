import AppKit

/// The planner tab. The days are relative to today, so what the pictures show changes.
func testPlanner() throws {
    let today = Day.today(), week = today.week(startingOn: Calendar.current.firstWeekday)
    /// Another day of this week, so that both are on one page.
    let other = today == week[6] ? week[5] : today + 1
    func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
    func text(_ day: Day) -> String { disk(file(DailyNote.path(day))) }
    try fm.createDirectory(at: file("Daily"), withIntermediateDirectories: true)
    try Data("## Schedule\n- [x] 09:00–10:30 Torts lecture\n- [ ] 10:00–11:00 Call Ann\n- 14:00–14:30 Lunch\n- [ ] 23:00 Late\n\n## Tasks\n- [ ] Read Mabo #law\n- [ ] Print guide\n- [/] Essay plan, which has a name long enough to need a second line in a column\n\n## Notes\n- 08:10 **Bring** the book\n".utf8).write(to: file(DailyNote.path(today)))
    try Data("## Tasks\n- [ ] Left over\n".utf8).write(to: file(DailyNote.path(week[0] + -3)))
    try Data("- [ ] Problem set 📅 \(today.text)\n- [ ] Old memo 📅 \((today + -9).text)\n".utf8).write(to: file("Law.md"))
    main.use(notes)
    wait(4) { main.indexer!.index.paths.count == 6 }

    // The tab
    PlannerController.Mode.saved = .day
    _ = main.open(plan)
    main.openPlanner(nil)
    let planner = main.content.planner!
    check(main.tabs.tabs.count == 2 && main.content.item == .planner && main.content.file == nil && window.title == "Planner", "opens in its own tab")
    main.tabs.select(0)
    main.openPlanner(nil)
    check(main.tabs.tabs.count == 2 && main.content.planner === planner && window.firstResponder === planner.view, "goes to it if it is open, with the keyboard")
    spin()
    var day: DayPage { planner.page as! DayPage }
    var items: [PlanItemView] { planner.stops.compactMap { $0 as? PlanItemView } }
    func item(_ title: String) -> PlanItemView { items.first { $0.item.title.hasPrefix(title) }! }
    func has(_ title: String) -> Bool { items.contains { $0.item.title == title } }
    func press(_ key: String, _ code: UInt16 = 0, _ held: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
        window.firstResponder!.keyDown(with: event)
    }
    let up = "\u{F700}", down = "\u{F701}", left = "\u{F702}", right = "\u{F703}"
    check(items.map(\.item.title).count == 9 && day.hours.blocks.map(\.item.title) == ["Torts lecture", "Call Ann", "Lunch"], "the day: \(items.map(\.item.title))")
    check(day.hours.blocks[0].frame.maxX <= day.hours.blocks[1].frame.minX && day.hours.blocks[2].frame.width > day.hours.blocks[0].frame.width * 1.5, "blocks that overlap are side by side")
    let carry = planner.stops.first { $0.key == "carry" }
    check(carry != nil && carry!.superview!.subviews.contains { $0.accessibilityValue() as? String == "1 unfinished task from \((week[0] + -3).plainName(from: today) == "Yesterday" ? "yesterday" : (week[0] + -3).name)" }, "offers to carry over")
    check(planner.stops.allSatisfy { $0.superview!.bounds.insetBy(dx: -1, dy: -1).contains($0.frame) } && day.firstDescendant(PlannerNotes.self)!.subviews[0].frame.width <= day.firstDescendant(PlannerNotes.self)!.bounds.width, "everything is inside what holds it")
    check(day.hours.blocks[0].frame.height == HoursView.hourHeight * 1.5 - 2, "as long as they last")
    snap("30-planner-day")

    // Adding, from the hours
    day.hours.scrollToVisible(day.hours.bounds)
    planner.focus(day.hours)
    planner.hour = 9
    press(right)
    check(planner.focused?.key == item("Torts").key, "from an hour to its block")
    press(left)
    check(planner.focused === day.hours, "and back")
    for _ in 1...3 { press(down) }
    press("\r")
    check(planner.hour == 12 && (planner.focused as? PlannerField)?.key == "title:" + today.text && planner.draft.text == "12:00–13:00", "an hour chosen: \(planner.draft.text)")
    check(window.firstResponder is PrivateTextView, "typed in the hardened editor")
    let field = planner.focused as! PlannerField
    field.currentEditor()!.insertText("Gym")
    planner.refresh()
    try Data("- [ ] New here 📅 \(today.text)\n".utf8).write(to: file("New.md"))
    main.filesChanged()
    wait(4) { has("New here") }
    check(has("New here") && (planner.focused as? PlannerField)?.stringValue == "Gym", "what is being typed stays when the page is drawn again")
    (planner.focused as! PlannerField).submit()
    check(text(today).contains("- [ ] 23:00 Late\n- [ ] 12:00–13:00 Gym\n\n") && has("Gym") && planner.draft.text == "13:00–14:00", "adds a block: \(text(today))")
    planner.choose(day.hours.hours.drawn(0.5, 0.6), isDrawn: true)
    check(planner.draft.text == "14:00–15:45", "drawn")
    planner.host!.jot("Remember", on: today)
    check(text(today).contains(" Remember\n"), "jots")

    // Keys on what is planned
    planner.focus(item("Gym"))
    press(down, 0, .option)
    check(text(today).contains("12:15–13:15 Gym") && planner.focused?.key == item("Gym").key, "a quarter hour later, with the keyboard still on it")
    press(down, 0, [.option, .shift])
    check(text(today).contains("12:15–13:30 Gym"), "longer")
    press(" ")
    check(text(today).contains("- [x] 12:15–13:30 Gym ✅ \(today.text)"), "done")
    press(" ")
    check(text(today).contains("- [/] 12:15–13:30 Gym\n"), "and on to in progress")
    planner.focus(item("Print"))
    press(up, 0, .option)
    check(text(today).contains("- [ ] Print guide\n- [ ] Read Mabo #law\n") && planner.focused?.key == item("Print").key, "up the list")
    press(up, 0, .option)
    check(text(today).contains("## Tasks\n- [ ] Print guide\n"), "no further than the top")
    press(right, 0, .option)
    check(!has("Print guide") && !text(today).contains("Print") && text(today + 1).contains("- [ ] Print guide\n") && planner.day == today, "to tomorrow")
    window.makeFirstResponder(planner.view)
    press(right)
    check(planner.day == today + 1 && has("Print guide"), "the next day")
    press("t")
    check(planner.day == today, "back to today")

    // Dragging
    func point(_ view: NSView, _ x: CGFloat, _ y: CGFloat) -> NSPoint { view.convert(NSPoint(x: x, y: y), to: nil) }
    func at(_ minute: Int) -> NSPoint { let box = day.hours.frame(TimeRange(minute)); return point(day.hours, box.midX, box.minY) }
    planner.scroll.documentView!.scroll(.zero)
    planner.carry(item("Read").item, to: at(8 * 60))
    check(day.hours.mark?.text == "08:00–09:00", "shows where it would go: \(day.hours.mark?.text ?? "-")")
    snap("31-planner-drag")
    planner.drop(item("Read").item, at: at(8 * 60))
    check(text(today).contains("- [ ] 08:00–09:00 Read Mabo #law\n") && day.hours.mark == nil && planner.carried.superview == nil, "a task onto the hours")
    let essay = item("Essay")
    planner.drop(item("Read").item, at: point(essay, 20, 2))
    check(text(today).contains("## Tasks\n- [ ] Read Mabo #law\n- [/] Essay"), "and off again, before another: \(text(today))")
    planner.drop(item("Problem set").item, at: at(8 * 60))
    check(!text(today).contains("Problem"), "a task in another note has no place on the hours")

    // With a real press, following the mouse
    func mouse(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent { NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
    func drag(_ view: NSView, _ from: NSPoint, _ to: NSPoint) {
        for event in [mouse(.leftMouseDragged, to), mouse(.leftMouseUp, to)] { NSApp.postEvent(event, atStart: false) }
        view.mouseDown(with: mouse(.leftMouseDown, from))
    }
    drag(day.hours, at(16 * 60), at(17 * 60 + 30))
    check(["16:00–17:30", "16:00–17:45"].contains(planner.draft.text) && planner.focused is PlannerField, "draws a block: \(planner.draft.text)")
    let lunch = item("Lunch")
    drag(lunch, point(lunch, 60, 2), at(13 * 60 + 30))
    check(text(today).contains("- 13:30–14:30 Lunch\n"), "resizes by the top edge: \(text(today))")
    let again = item("Lunch")
    drag(again, point(again, 60, 20), at(15 * 60))
    check(text(today).contains("14:30–15:30 Lunch\n"), "moves by where it is held: \(text(today))")

    // The week
    press("\u{1B}")
    window.makeFirstResponder(planner.view)
    press("w")
    check(planner.mode == .week && planner.page is WeekPage && PlannerController.Mode.saved == .week, "the week")
    spin()
    snap("32-planner-week")
    let page = planner.page as! WeekPage
    func column(_ day: Day) -> NSPoint { let field = planner.stops.first { $0.key == "add:" + day.text }!; return point(field, 20, -30) }
    planner.carry(item("Problem").item, to: column(other))
    check(page.drop(item("Problem").item, at: page.convert(column(other), from: nil), grip: 0)?.day == other, "over another day")
    planner.drop(item("Problem").item, at: column(other))
    check(disk(file("Law.md")).contains("Problem set 📅 \(other.text)"), "changes its date")
    wait(4) { items.first { $0.item.title == "Problem set" }?.item.day == other }
    check(item("Problem").item.day == other, "and shows it there")
    planner.focus(item("Call Ann"))
    press(other > today ? right : left, 0, .option)
    check(text(other).contains("## Schedule\n- [ ] 10:00–11:00 Call Ann\n") && planner.focused?.key == PlanItemView.key(item("Call Ann").item, other), "a block goes to another day, and the keyboard with it")
    planner.carry(item("Lunch").item, to: point(planner.bar.next, 5, 5))
    planner.turnPage()
    check(planner.day == today, "not at once")
    planner.turnPage(Date() + 1)
    check(planner.day == today + 7, "holding over Next turns the page")
    planner.drop(PlanItem(DailyNote(Array(text(today).utf16), path: DailyNote.path(today)).blocks.first { $0.title == "Lunch" }!, DailyNote.path(today), today), at: column(today + 7))
    check(text(today + 7).contains("- 14:30–15:30 Lunch\n") && !text(today).contains("Lunch"), "to another week")
    (planner.stops.first { $0.key == "day:" + (today + 7).text } as! PlannerButton).performClick(nil)
    check(planner.mode == .day && planner.day == today + 7, "a day's name opens it")
    planner.goToToday()

    // Every control can be reached with Tab, and with the arrows
    let all = planner.stops.count
    var reached: Set<String> = []
    for _ in 0..<all { press("\t"); if let key = planner.focused?.key { reached.insert(key) } ; if window.firstResponder is NSTextView { _ = planner.leave(planner.focused as! PlannerField, #selector(NSResponder.insertTab(_:))); planner.focused.map { _ = reached.insert($0.key) } } }
    check(reached == Set(planner.stops.map(\.key)), "Tab reaches everything but \(Set(planner.stops.map(\.key)).subtracting(reached))")

    // Beside a note, and a narrow pane
    planner.host!.openBeside(today)
    spin()
    check(main.panes.inOrder.count == 2 && main.content.file == file(DailyNote.path(today)) && main.panes.inOrder[0].current.planner === planner, "the note opens beside it")
    let view = main.editor.textView
    view.setSelectedRange((view.string as NSString).range(of: "Essay"))
    view.insertText("Thesis", replacementRange: view.selectedRange())
    check(main.editor.save(), "saves")
    main.filesChanged()
    wait(4) { has("Thesis plan, which has a name long enough to need a second line in a column") }
    check(items.contains { $0.item.title.hasPrefix("Thesis") }, "follows what is typed in the note")
    snap("33-planner-beside")
    main.panes.show(main.panes.inOrder[0].current)
    planner.show(.week)
    spin()
    snap("34-planner-narrow")

    // Closing, reopening and launching again
    main.closeTab(nil)
    check(!main.panes.allTabs.contains { $0.planner != nil }, "closes")
    main.reopenClosedTab(nil)
    check(main.content.planner?.mode == .week, "comes back as it was")
    let saved = Session.defaults.dictionary(forKey: "openTabs")!
    main.use(notes)
    Session.defaults.set(saved, forKey: "openTabs")
    main.use(notes, restoringTabs: true)
    check(main.content.item == .planner && main.content.planner?.day == today, "is open again at launch")
    main.panes.split(.right)
    check(main.panes.allTabs.filter { $0.planner != nil }.count == 2, "can be in two panes")
    main.panes.merge()
    check(main.tabs.tabs.filter { $0.item == .planner }.count == 1, "but once in each")

    // Dark
    ThemeStore.shared = ThemeStore(defaults: Session.defaults, bundled: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes"), imported: scratch.appendingPathComponent("Themes"))
    window.appearance = NSAppearance(named: .darkAqua)
    ThemeStore.shared.choose("Reedlight Night", dark: true)
    ThemeStore.shared.choose("Reedlight Day", dark: false)
    main.content.planner!.show(.day)
    spin()
    snap("35-planner-dark")
    window.appearance = NSAppearance(named: .aqua)
    let last = main.content.planner!
    (last.page as! DayPage).hours.scrollToVisible(NSRect(x: 0, y: 700, width: 10, height: 60))
    spin()
    snap("36-planner-foot")
    last.show(.week)
    spin()
    snap("37-planner-reedlight-week")
}
