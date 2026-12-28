import AppKit

/// The planner's month, the small calendar beside a day, and the planner's settings.
func testMonth() throws {
    let today = Day.today(), first = today.firstOfMonth
    /// Two days in the middle of this month, neither of them today.
    let from = first + (today.dayOfMonth == 10 ? 11 : 9), to = first + (today.dayOfMonth == 17 ? 17 : 16)
    func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
    func text(_ day: Day) -> String { disk(file(DailyNote.path(day))) }
    try fm.createDirectory(at: file("Daily"), withIntermediateDirectories: true)
    let tasks = (1...12).map { "- [ ] Reading \($0)\n" }.joined()
    try Data("## Schedule\n- [ ] 09:00–10:00 Moot\n\n## Tasks\n\(tasks)".utf8).write(to: file(DailyNote.path(from)))
    try Data("- [ ] Essay 📅 \(from.text)\n".utf8).write(to: file("Law.md"))
    main.use(notes)
    wait(4) { main.indexer!.index.paths.contains("Law.md") && main.indexer!.index.paths.contains(DailyNote.path(from)) }

    PlannerController.Mode.saved = .day
    main.openPlanner(nil)
    let planner = main.content.planner!
    func press(_ key: String, _ held: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)!
        window.firstResponder!.keyDown(with: event)
    }
    let up = "\u{F700}", down = "\u{F701}", left = "\u{F702}", right = "\u{F703}"
    func cell(_ day: Day) -> MonthCell { planner.stops.compactMap { $0 as? MonthCell }.first { $0.day == day }! }
    func point(_ view: NSView, _ x: CGFloat, _ y: CGFloat) -> NSPoint { view.convert(NSPoint(x: x, y: y), to: nil) }
    func mouse(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent { NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }

    // The month
    press("m")
    spin()
    check(planner.mode == .month && planner.page is MonthPage && PlannerController.Mode.saved == .month, "M shows the month, also in the first empty tab")
    check(planner.stops.filter { $0 is MonthCell }.count == 42 && cell(from).summary.total == 14, "six weeks, with what is planned")
    let listed = cell(from).listed
    check(listed.first?.title == "Moot" && listed.count < 14 && listed.count >= 1, "lists what fits: \(listed.map(\.title))")
    snap("40-month")

    // Moving something to another day
    let moot = listed[0]
    planner.carry(moot, to: point(cell(to), 30, 30))
    check(cell(to).isTarget && !cell(from).isTarget, "shows where it would go")
    planner.drop(moot, at: point(cell(to), 30, 30))
    check(text(to).contains("- [ ] 09:00–10:00 Moot\n") && !text(from).contains("Moot"), "a block goes to another day with its time")
    check(planner.mode == .month && !cell(to).isTarget, "and the month stays")
    let essay = PlanItemFinder.item("Essay", cell(from).summary)!
    planner.drop(essay, at: point(cell(to), 30, 30))
    check(disk(file("Law.md")).contains("Essay 📅 \(to.text)"), "a task in another note changes its date")
    let reading = cell(from).listed[0]
    for event in [mouse(.leftMouseDragged, point(cell(to), 30, 30)), mouse(.leftMouseUp, point(cell(to), 30, 30))] { NSApp.postEvent(event, atStart: false) }
    cell(from).mouseDown(with: mouse(.leftMouseDown, point(cell(from), 30, 30)))
    check(text(to).contains("- [ ] \(reading.title)\n") && planner.mode == .month, "dragged with the mouse")

    // Keys
    planner.go(to: from, .month)
    planner.focus(cell(from))
    press(right)
    check(planner.day == from + 1 && planner.focused?.key == MonthCell.key(from + 1), "→ goes to the next day, with the keyboard")
    press(down)
    press(left)
    press(up)
    check(planner.day == from && planner.focused?.key == MonthCell.key(from), "and round again")
    planner.go(to: first, .month)
    planner.focus(cell(first))
    press(left)
    check(planner.day == first + -1 && planner.focused?.key == MonthCell.key(first + -1), "past the first is the month before")
    let shown = (first + -1).month(startingOn: PlannerSettings.firstWeekday)
    planner.go(to: shown[0], .month)
    planner.step(1)
    check(planner.day == shown[0].firstOfMonth(after: 1), "Next is the first of the next month")
    planner.goToToday()
    var tabbed = 0
    window.makeFirstResponder(planner.view)
    for _ in 0..<20 { press("\t"); if planner.focused is MonthCell { tabbed += 1; check(planner.focused?.key == MonthCell.key(today), "Tab stops at the chosen day") } }
    check(tabbed >= 1 && tabbed < 6, "once a round: \(tabbed)")
    planner.go(to: from, .month)
    planner.focus(cell(from))
    press("\r")
    check(planner.mode == .day && planner.day == from, "↩ opens the day")

    // The small calendar
    var calendar: MiniCalendar { planner.stops.compactMap { $0 as? MiniCalendar }.first! }
    let box = calendar.place
    check(calendar.day(at: NSPoint(x: box.midX, y: box.midY)) == from, "the calendar is at the day")
    planner.focus(calendar)
    calendar.scrollToVisible(calendar.bounds)
    spin()
    snap("41-calendar")
    press(right)
    check(planner.cursor == from + 1 && planner.day == from && planner.focused is MiniCalendar, "the arrows look about without leaving the day")
    press(down)
    press("\r")
    check(planner.day == from + 8 && planner.mode == .day && planner.focused is MiniCalendar, "↩ goes there")
    (planner.stops.first { $0.key == "calendar:next" } as! PlannerButton).performClick(nil)
    check(planner.cursor == first.firstOfMonth(after: 1) && planner.day == from + 8, "its own Next shows another month")
    let there = calendar.place
    calendar.mouseDown(with: mouse(.leftMouseDown, point(calendar, there.midX, there.midY)))
    check(planner.day == first.firstOfMonth(after: 1), "a click goes to a day")

    // Settings
    PlannerSettings.hours = PlanHours(first: 8, last: 18)
    spin()
    check((planner.page as! DayPage).hours.hours.first == 8 && planner.hours.last == 18, "the hours change at once")
    Session.defaults.set(30, forKey: "plannerFirstHour")
    Session.defaults.set(-4, forKey: "plannerLastHour")
    check(PlannerSettings.hours.first == 23 && PlannerSettings.hours.last == 24, "whatever is saved, there is an hour")
    PlannerSettings.hours = PlanHours()
    PlannerSettings.blockLength = 90
    check(TimeRange.usual == 90, "new blocks are as long as chosen")
    PlannerSettings.blockLength = 60
    planner.show(.month)
    for (start, name) in [(1, "Sun"), (2, "Mon")] {
        PlannerSettings.weekStart = start
        check(planner.stops.compactMap { $0 as? MonthCell }.first?.day.shortWeekday == name, "weeks start on \(name)")
    }
    PlannerSettings.weekStart = nil
    main.closeTab(nil)
    main.openAtLaunch()
    check(!main.panes.allTabs.contains { $0.planner != nil }, "nothing more at launch, unless chosen")
    PlannerSettings.atLaunch = .both
    main.openAtLaunch()
    check(main.panes.allTabs.contains { $0.planner != nil } && main.content.file == file(DailyNote.path(today)), "both at launch, the note in front")
    let count = main.tabs.tabs.count
    main.openAtLaunch()
    check(main.tabs.tabs.count == count, "once each")
    PlannerSettings.atLaunch = .nothing

    // Its page in Settings, in a narrow pane, and dark
    let settings = PlannerSettingsPage()
    let holder = NSWindow(contentViewController: settings)
    holder.isReleasedWhenClosed = false
    settings.viewWillAppear()
    check(settings.view.fittingSize.height > 200, "has its settings")
    holder.close()
    main.openPlanner(nil)
    main.panes.split(.right)
    spin()
    snap("42-month-narrow")
    main.panes.merge()
    ThemeStore.shared = ThemeStore(defaults: Session.defaults, bundled: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes"), imported: scratch.appendingPathComponent("Themes"))
    ThemeStore.shared.choose("Reedlight Night", dark: true)
    ThemeStore.shared.choose("Reedlight Day", dark: false)
    window.appearance = NSAppearance(named: .darkAqua)
    spin()
    snap("43-month-dark")
    window.appearance = NSAppearance(named: .aqua)
    spin()
    snap("44-month-reedlight")
}

enum PlanItemFinder {
    static func item(_ title: String, _ summary: DaySummary) -> PlanItem? { (summary.blocks + summary.tasks + summary.others).first { $0.title == title } }
}
