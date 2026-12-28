import Foundation

private func item(_ line: String, _ n: Int = 0, _ note: String = "Notes/Torts.md") -> TaskItem {
    var task = NoteFacts(Array(line.utf16)).tasks[0]
    task.line = n
    return TaskItem(note, task)
}

/// The examples are Reedlight's, so that both apps read and write tasks the same way.
func testTasks() {
    let today = Day("2026-11-13")!

    // Days
    check((Day("2026-12-30")! + 3).text == "2027-01-02" && Day("2024-03-01")! - Day("2024-02-28")! == 2, "adds days")
    for bad in ["2026-02-30", "2026-1-1", "", "x", "2026-11", "99999999999999999999-01-01"] { check(Day(bad) == nil, "not a day: \(bad)") }
    check([0, 1, -1, -3].map { (today + $0).name(from: today) } == ["Today", "Tomorrow", "Yesterday", "3 days overdue"], "near days")

    // Fields
    let f = TaskFields("Read Donoghue v Stevenson 📅 2026-11-20 ⏳ 2026-11-18 🛫 2026-11-17 ⏫ #torts #reading #1")
    check(f.due?.text == "2026-11-20" && f.scheduled?.text == "2026-11-18" && f.start?.text == "2026-11-17" && f.priority == .high, "symbols")
    check(f.text == "Read Donoghue v Stevenson #torts #reading #1" && f.tags == ["torts", "reading"], "words and tags: \(f)")
    check(TaskFields("Tutorial 📅 2026-11-20 14:30 🔺").time == "14:30" && TaskFields("Call ⏰ 9:05").time == "09:05", "times")
    let done = TaskFields("Essay ✅ 2026-11-12 ➕ 2026-11-01")
    check(done.done?.text == "2026-11-12" && done.text == "Essay", "done")
    let d = TaskFields("Moot prep [due:: 2026-11-21T09:30] [priority:: high] (scheduled:: 2026-11-19) [court:: HCA]")
    check(d.due?.text == "2026-11-21" && d.time == "09:30" && d.priority == .high && d.scheduled?.text == "2026-11-19" && d.text == "Moot prep [court:: HCA]", "fields: \(d)")
    check(TaskFields("x [priority:: banana] 📅 2026-02-30").text == "x [priority:: banana] 📅 2026-02-30", "leaves what it can't read")
    check(TaskFields("🗓️ 2026-11-20 a").due != nil && TaskFields("a ⏫️").priority == .high, "symbols with a style mark")
    check(TaskFields("Read *Donoghue v Stevenson* and [[Duty|the duty]] #torts").title == "Read Donoghue v Stevenson and the duty", "title")

    // Editing lines
    func changed(_ line: String, _ change: TaskChange, _ want: String?) { let got = TaskLine.changed(line, change); check(got == want, "\(line) \(change): \(got ?? "nil")") }
    changed("- [ ] Read 📅 2026-11-20", .toggle(stamp: today), "- [x] Read 📅 2026-11-20 ✅ 2026-11-13")
    changed("- [x] Read 📅 2026-11-20 ✅ 2026-11-13", .toggle(stamp: today), "- [ ] Read 📅 2026-11-20")
    changed("- [ ] Read [due:: 2026-11-20]", .toggle(stamp: today), "- [x] Read [due:: 2026-11-20] [completion:: 2026-11-13]")
    changed("- [x] Read [completion:: 2026-11-13]", .toggle(stamp: nil), "- [ ] Read")
    changed("> \t1. [/] Indented", .toggle(stamp: nil), "> \t1. [x] Indented")
    changed("- [x] Read ✅ 2026-11-01", .mark("/", stamp: nil), "- [/] Read")
    changed("- [ ] A 📅 2026-11-20 ⏫", .due(Day("2026-11-25")), "- [ ] A ⏫ 📅 2026-11-25")
    changed("- [ ] A 📅 2026-11-20 14:00", .due(Day("2026-11-25")), "- [ ] A 📅 2026-11-25 ⏰ 14:00")
    changed("- [ ] A [due:: 2026-11-20T09:00]", .due(Day("2026-11-25")), "- [ ] A [due:: 2026-11-25T09:00]")
    changed("- [ ] A [priority:: high]", .due(today), "- [ ] A [priority:: high] [due:: 2026-11-13]")
    changed("- [ ] A 📅 2026-11-20 ⏰ 14:00", .due(nil), "- [ ] A")
    changed("- [ ] A ⏫ 📅 2026-11-20", .priority(.low), "- [ ] A 📅 2026-11-20 🔽")
    changed("- [ ] A [priority:: high]", .priority(.highest), "- [ ] A [priority:: highest]")
    changed("- [ ] A 🔺", .priority(.normal), "- [ ] A")
    changed("- not a task", .toggle(stamp: nil), nil)

    // In a note
    let note = "# T\r\n```\n- [ ] a\n```\n- [ ] é😀\r\n- [ ] a\n- [ ] b\n- [ ] b\n"
    func edit(_ mark: Character, _ text: String, _ line: Int) -> String? {
        let units = Array(note.utf16)
        return TaskEditor.edit(units, .init(mark: mark, text: text, line: line, indent: 0), .toggle(stamp: nil)).map { String(decoding: TextEdit.apply([$0], to: units), as: UTF16.self) }
    }
    check(edit(" ", "é😀", 4) == note.replacingOccurrences(of: "- [ ] é", with: "- [x] é"), "keeps line ends")
    check(edit(" ", "a", 2)?.contains("```\n- [ ] a\n```") == true && edit(" ", "a", 2)?.contains("- [x] a\n- [ ] b") == true, "a task that has moved, and never one in code")
    check(edit(" ", "b", 7)?.hasSuffix("- [ ] b\n- [x] b\n") == true && edit(" ", "b", 0) == nil && edit("x", "a", 5) == nil, "never the wrong one")
    func add(_ text: String) -> String { let u = Array(text.utf16); return String(decoding: TextEdit.apply([TaskEditor.add(" n ", due: today, to: u)], to: u), as: UTF16.self) }
    check(add("") == "- [ ] n 📅 2026-11-13\n" && add("- [ ] m\n\n") == "- [ ] m\n- [ ] n 📅 2026-11-13\n", "adds at the end")

    // Order and groups
    let all = [item("- [x] done 📅 2026-11-10", 7), item("- [ ] no date highest 🔺", 5), item("- [ ] tomorrow 📅 2026-11-14", 4), item("- [ ] today 18:00 📅 2026-11-13 18:00", 3),
               item("- [/] overdue 📅 2026-11-10", 1), item("- [ ] scheduled later 📅 2026-11-14 ⏳ 2026-11-14", 6), item("- [ ] today high 📅 2026-11-13 ⏫", 2)]
    func groups(_ view: TaskView, _ items: [TaskItem]? = nil) -> [String] { view.groups(items ?? all, today: today, minutes: 720).flatMap { ["[\($0.title)]"] + $0.tasks.map(\.fields.title) } }
    check(groups(TaskView()) == ["[Overdue]", "overdue", "[Today]", "today high", "today 18:00", "[Tomorrow]", "tomorrow", "scheduled later", "[No date]", "no date highest"], "most urgent first: \(groups(TaskView()))")
    check(groups(TaskView(show: .done)) == ["[Done]", "done"], "done")
    check(groups(TaskView(show: .all, order: .due, grouping: .none)).prefix(5) == ["[All]", "done", "overdue", "today high", "today 18:00"], "soonest first: \(groups(TaskView(show: .all, order: .due, grouping: .none)))")
    check(groups(TaskView(order: .priority, grouping: .priority)).prefix(4) == ["[Highest priority]", "no date highest", "[High priority]", "today high"], "by priority")
    let tagged = [item("- [ ] a #torts", 0, "Law/A.md"), item("- [ ] b #contract #Torts", 1, "Law/A.md"), item("- [ ] c", 2, "C.md")]
    check(groups(TaskView(grouping: .tag), tagged) == ["[#contract]", "b", "[#torts]", "a", "b", "[No tag]", "c"], "by tag: \(groups(TaskView(grouping: .tag), tagged))")
    check(groups(TaskView(grouping: .folder), tagged) == ["[Law]", "a", "b", "[Top folder]", "c"] && groups(TaskView(grouping: .note), tagged) == ["[C]", "c", "[Law/A]", "a", "b"], "by folder and note")
    check(groups(TaskView(grouping: .none, folder: "Law"), tagged) == ["[All]", "a", "b"] && groups(TaskView(grouping: .none, folder: "Gone"), tagged).count == 4, "one folder")

    // Many tasks
    let lines = (0..<10_000).map { NoteFacts.Task(mark: " ", text: "Task \($0) 📅 2026-11-\(10 + $0 % 20) ⏫ #tag\($0 % 9)", line: $0, indent: 0) }
    let time = ContinuousClock().measure { _ = TaskView().groups(lines.map { TaskItem("A.md", $0) }, today: today, minutes: 0) }
    print("tasks: 10000 with dates in \(time)")
    check(time < .seconds(2), "sorting tasks took \(time)")
}
