import AppKit

func testDaily() throws {
    let drawbridge = main.drawbridge, field = drawbridge.view.field, today = Day.today()
    func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
    func text(_ day: Day) -> String { (try? String(contentsOf: file(DailyNote.path(day)), encoding: .utf8)) ?? "" }
    func key(_ command: Selector) { _ = drawbridge.control(field, textView: PrivateTextView(), doCommandBy: command) }
    let down = #selector(NSResponder.moveDown(_:)), left = #selector(NSResponder.moveLeft(_:)), right = #selector(NSResponder.moveRight(_:))
    func pick(_ title: String) {
        drawbridge.show(keeping: drawbridge.titles.firstIndex(of: title) ?? -1)
        check(drawbridge.selected?.title == title, "finds \(title) in \(drawbridge.titles)")
    }
    try fm.createDirectory(at: file("Daily"), withIntermediateDirectories: true)
    try Data("## Schedule\n- [ ] 09:00–10:00 Old meeting\n\n## Tasks\n- [ ] Revise negligence ⏫\n  - [ ] Read Caparo\n- [x] Finished\n".utf8).write(to: file(DailyNote.path(today + -2)))
    try Data("- [ ] Late essay 📅 \((today + -3).text)\n- [ ] Read 📅 \(today.text)\n- [ ] Planned ⏳ \((today + -1).text)\n- [ ] Next 📅 \((today + 1).text)\n".utf8).write(to: file("Law.md"))
    main.use(notes)
    wait(4) { main.indexer!.index.paths.count == 5 }

    // Today, with no note yet
    main.showDaily(nil)
    check(drawbridge.titles == ["Week", "Open in Planner", today.fullName, "Add to this day", "Carry over 2 tasks", "[Tasks  1]", "Read", "[Overdue  1]", "Late essay", "[Other days  1]", (today + -2).fullName], "today: \(drawbridge.titles)")
    check(!fm.fileExists(atPath: file(DailyNote.path(today)).path), "looking makes nothing")
    pick("Carry over 2 tasks")
    drawbridge.accept()
    wait(4) { drawbridge.titles.contains("Revise negligence") && !drawbridge.titles.contains("Carry over 2 tasks") }
    check(text(today).contains("## Tasks\n- [ ] Revise negligence ⏫\n- [ ] Read Caparo\n\n## Notes") && drawbridge.isOpen, "carries over: \(text(today))")

    // Adding
    pick("Add to this day")
    drawbridge.accept()
    drawbridge.type("!9am-10:30am Torts tutorial")
    check(drawbridge.selected?.title == "Add “09:00–10:30 Torts tutorial” to today’s note", "reads the time: \(drawbridge.titles)")
    drawbridge.accept()
    wait(4) { drawbridge.titles.contains("Torts tutorial") }
    check(text(today).contains("## Schedule\n- [ ] 09:00–10:30 Torts tutorial\n") && drawbridge.slab == .daily, "adds to the schedule")
    pick("Torts tutorial")
    check(drawbridge.selected?.detail == "09:00–10:30" && drawbridge.space(), "a block can be checked off")
    wait(4) { drawbridge.selected?.isStruck == true }
    check(text(today).contains("- [x] 09:00–10:30 Torts tutorial ✅ \(today.text)"), "is checked off")
    shot(field.window!, "21-daily")

    // The week
    drawbridge.show(.daily)
    key(down)
    check(drawbridge.selected?.strip?.chosen == today && drawbridge.selected?.strip?.items.contains { $0.day == today && $0.hasNote && $0.hasTasks } == true, "marks on the week")
    key(right)
    check(drawbridge.day == today + 1 && drawbridge.titles.contains("Next") && drawbridge.titles.contains("Back to today") && drawbridge.selected?.strip != nil, "the next day: \(drawbridge.titles)")
    key(left); key(#selector(NSResponder.moveWordLeft(_:)))
    check(drawbridge.day == today + -7, "a week back")
    pick("Back to today")
    drawbridge.accept()
    check(drawbridge.day == today, "back to today")
    check(DayStripView.index(at: 20, width: 720) == 0 && DayStripView.index(at: 360, width: 720) == 3 && DayStripView.index(at: 9_999, width: 720) == 6, "clicks on days")

    // The planner, on the day chosen
    PlannerController.Mode.saved = .month
    drawbridge.show(.daily)
    key(down); key(right); key(right)
    let chosen = drawbridge.day
    key(down)
    check(chosen == today + 2 && drawbridge.selected?.title == "Open in Planner", "the button is under the week: \(drawbridge.selected?.title ?? "-")")
    shot(field.window!, "21-planner-button")
    drawbridge.accept()
    check(!drawbridge.isOpen && main.content.planner?.day == chosen && main.content.planner?.mode == .day, "opens the planner on that day")
    spin()
    snap("21-planner")
    // The list takes its clicks, as for its other rows. It ignores made-up ones, so they can't be tried here.
    main.showDaily(nil)
    drawbridge.day = today
    pick("Open in Planner")
    let list = drawbridge.view.table, box = list.rect(ofRow: list.selectedRow)
    check([20, 60, 120].allSatisfy { list.window!.contentView!.superview!.hitTest(list.convert(NSPoint(x: $0, y: box.midY), to: nil)) === list } && list.canClick(list.selectedRow), "clicks on the button reach the list")
    drawbridge.accept()
    check(main.content.planner?.day == today && main.panes.allTabs.filter { $0.planner != nil }.count == 1, "another day, in the same tab")
    main.showDaily(nil)

    // Moving a task to a day whose note is not made yet, with the first note open in a tab
    pick(today.fullName)
    drawbridge.accept()
    check(main.content.file == file(DailyNote.path(today)) && !drawbridge.isOpen, "opens the note")
    main.showDaily(nil)
    pick("Revise negligence")
    key(right)
    pick("Move to tomorrow")
    drawbridge.accept()
    wait(4) { main.indexer!.index.paths.contains(DailyNote.path(today + 1)) }
    check(text(today + 1).contains("## Tasks\n- [ ] Revise negligence ⏫\n\n") && !main.editor.textView.string.contains("Revise") && !text(today).contains("Revise"), "moves: \(text(today + 1))")
    main.editor.textView.undoManager!.undo()
    check(main.editor.textView.string.contains("Revise"), "can be undone in its tab")
    check(main.editor.save(), "saves")

    // Commands
    let item = NSMenuItem()
    item.tag = 1
    main.openNextDay(item)
    check(main.content.file == file(DailyNote.path(today + 1)), "the next day's note")
    item.tag = -1
    main.openNextDay(item); main.openNextDay(item)
    check(main.content.file == file(DailyNote.path(today + -2)), "skips days with none")
    main.openDay(item)
    check(main.content.file == file(DailyNote.path(today + -1)) && text(today + -1) == DailyNote.new(today + -1), "makes yesterday's")
    drawbridge.show(.coffer)
    drawbridge.close()
}
