import Foundation

func testPlanner() {
    let day = Day("2026-12-10")!, path = DailyNote.path(day)
    func units(_ s: String) -> [UInt16] { Array(s.utf16) }
    func applied(_ edit: TextEdit?, _ s: String) -> String? { edit.map { String(decoding: TextEdit.apply([$0], to: units(s)), as: UTF16.self) } }
    func items(_ s: String) -> [PlanItem] {
        let plan = DailyNote(units(s), path: path)
        return plan.blocks.map { PlanItem($0, path, day) } + plan.tasks.map { PlanItem($0, day) }
    }
    func item(_ s: String, _ title: String) -> PlanItem { items(s).first { $0.title == title }! }

    check([-9, -1, 0, 1, 3].map { (day + $0).plainName(from: day) } == [(day + -9).name, "Yesterday", "Today", "Tomorrow", "Sunday"], "names of days")

    // The smallest change
    check(TextEdit.between(units("abcd"), units("abXd")) == TextEdit(range: NSRange(location: 2, length: 1), text: "X") && TextEdit.between([], []) == nil, "one change")
    for (a, b) in [("aa", "aaa"), ("aaa", "aa"), ("", "x"), ("x", ""), ("📅", "📆"), ("a📅b", "a🔅b"), ("ab\r\nc", "ab\nc")] {
        let edit = TextEdit.between(units(a), units(b))
        check(applied(edit, a) == b && edit?.text.unicodeScalars.contains("\u{FFFD}") == false, "from \(a) to \(b)")
    }

    // Times on a line
    let nine = TimeRange(540, 600)
    let cases: [(String, TimeRange?, String)] = [
        ("- [ ] 08:00–08:30 Read #law", nine, "- [ ] 09:00–10:00 Read #law"), ("- [x] Read ⏰ 14:30 ⏫", nine, "- [x] 09:00–10:00 Read ⏫"),
        ("- 08:00 Lecture", nine, "- 09:00–10:00 Lecture"), ("- 08:00 Lecture", nil, "- [ ] Lecture"), ("  1. [/] 08:00 Half", nil, "  1. [/] Half"),
        ("- [ ] Read 📅 2026-12-10 14:30", nil, "- [ ] Read 📅 2026-12-10"), ("* [ ] Read [due:: 2026-12-10T14:30] [time:: 14:30]", nil, "* [ ] Read [due:: 2026-12-10]"),
        ("> - [ ] 08:00 Quoted", nine, "> - [ ] 09:00–10:00 Quoted"), ("not a list", nine, "not a list"),
    ]
    for (raw, time, new) in cases { check(DailyNote.retimed(raw, time) == new, "\(raw) became \(DailyNote.retimed(raw, time))") }

    // Moving within a day
    let note = "## Schedule\n- [ ] 09:00–10:30 Torts\n  - bring notes\n- 11:00 Lecture\n\n## Tasks\n- [ ] A\n  - [ ] A1\n- [ ] B\n- [ ] C\n\n## Notes\nx\n"
    func move(_ title: String, _ time: PlanDrop.Time = .same, _ beside: (String, Bool)? = nil, in s: String? = nil) -> String? {
        let s = s ?? note
        return applied(DailyNote.move(item(s, title), PlanDrop(day: day, time: time, beside: beside.map { .init(item: item(s, $0.0), isAfter: $0.1) }), in: units(s)), s)
    }
    check(move("Torts", .at(13 * 60)) == note.replacing("- [ ] 09:00–10:30 Torts\n  - bring notes\n- 11:00 Lecture\n", with: "- 11:00 Lecture\n- [ ] 13:00–14:30 Torts\n  - bring notes\n"), "a block keeps its length: \(move("Torts", .at(780)) ?? "-")")
    check(move("Torts", .at(23 * 60 + 55))?.contains("23:44–23:59 Torts") == true && move("B", .at(-5))?.contains("## Schedule\n- [ ] 09:00–10:30 Torts\n  - bring notes\n- 11:00 Lecture\n- [ ] 00:00–01:00 B\n\n") == true, "within the day")
    check(move("Lecture", .none, ("B", false))?.contains("- [ ] Lecture\n- [ ] B\n- [ ] C\n") == true, "a block becomes a task")
    check(move("C", .same, ("A", false))?.contains("## Tasks\n- [ ] C\n- [ ] A\n  - [ ] A1\n- [ ] B\n\n") == true, "before another")
    check(move("C", .same, ("A", true))?.contains("- [ ] A\n  - [ ] A1\n- [ ] C\n- [ ] B\n\n") == true, "after another and what is under it")
    check(move("A", .same, ("C", true))?.contains("## Tasks\n- [ ] B\n- [ ] C\n- [ ] A\n  - [ ] A1\n\n") == true, "takes what is under it along")
    check(move("C", .same, ("A1", false))?.contains("- [ ] A\n  - [ ] C\n  - [ ] A1\n") == true, "as far in as what it is beside")
    check(move("B") == nil && move("B", .same, ("B", true)) == nil && move("Torts", .at(540)) == nil && move("B", .same, ("C", false)) == nil, "nothing to change")
    let short = "- [ ] a\r\n- [ ] b"
    check(move("a", .same, ("b", true), in: short) == "- [ ] b\r\n- [ ] a" || move("a", .same, ("b", true), in: short) == "- [ ] b\r\n- [ ] a\r\n", "the last line: \(move("a", .same, ("b", true), in: short) ?? "-")")

    // Finding it again
    let lecture = item(note, "Lecture"), above = "new\n" + note
    check(lecture.line(in: units(above)) == 4 && lecture.line(in: units("gone")) == nil, "after a change above it")
    check(lecture.line(in: units("- 11:00 Lecture\nx\n- 11:00 Lecture")) == nil, "not when it could be either")
    check(applied(DailyNote.retime(lecture, TimeRange(660, 705), in: units(note)), note)?.contains("- 11:00–11:45 Lecture\n") == true && DailyNote.retime(item(note, "Torts"), TimeRange(540, 630), in: units(note)) == nil, "resizing")

    // To another day
    let taken = DailyNote.take(item(note, "Torts"), for: .same, from: units(note))!
    let fresh = DailyNote.new(day + 1)
    check(applied(DailyNote.put(taken.lines, nil, in: units(fresh)), fresh)?.contains("## Schedule\n- [ ] 09:00–10:30 Torts\n  - bring notes\n") == true, "into the schedule")
    let line = { (raw: String) in TaskLine.changed(raw, .day(from: day, to: day + 1)) }
    check(line("- [ ] a 📅 2026-12-10 ⏳ 2026-12-09") == "- [ ] a 📅 2026-12-11 ⏳ 2026-12-09" && line("- [ ] a [scheduled:: 2026-12-10]") == "- [ ] a [scheduled:: 2026-12-11]" && line("- [ ] a ✅ 2026-12-10") == "- [ ] a ✅ 2026-12-10", "the date that put it there")

    // The notes
    check(DailyNote.notes(in: units("## Notes\n\nOne\n### More\ntwo\n\n## Tasks\n- [ ] a")) == "One\n### More\ntwo" && DailyNote.notes(in: units("## Notes")) == "" && DailyNote.notes(in: units("x")) == "", "notes")

    // Months
    let feb = Day("2026-02-14")!, page = feb.month(startingOn: 2)
    check(page.count == 42 && page[0].text == "2026-01-26" && page[41].text == "2026-03-08" && feb.month(startingOn: 1)[0].text == "2026-02-01", "six weeks: \(page[0].text) to \(page[41].text)")
    check([-14, -2, -1, 0, 1, 2, 11, 24].map { Day("2026-01-31")!.firstOfMonth(after: $0).text } == ["2024-11-01", "2025-11-01", "2025-12-01", "2026-01-01", "2026-02-01", "2026-03-01", "2026-12-01", "2028-01-01"], "months before and after")
    check(feb.isInMonth(of: Day("2026-02-28")!) && !feb.isInMonth(of: Day("2025-02-14")!), "in a month")

    // The hours
    let hours = PlanHours()
    check(hours.height(6 * 60) == 0 && hours.height(14 * 60) == 0.5 && hours.height(23 * 60) == 1 && hours.minute(0.5) == 840 && hours.minute(2) == 1320, "heights")
    check(hours.drawn(0.5, 0.5).text == "14:00–14:15" && hours.drawn(0.52, 0.501).text == "14:00–14:30" && hours.drawn(1, 1).text == "21:45–22:00", "drawing: \(hours.drawn(0.52, 0.501).text)")
    check(hours.start(1, length: 90) == 1230 && hours.start(-1, length: 90) == 360, "a drop stays on the hours")
    func columns(_ times: [(Int, Int)]) -> String { PlanHours.columns(times.map { TimeRange($0.0, $0.1) }).map { "\($0.column)/\($0.of)" }.joined(separator: " ") }
    check(columns([(0, 60), (30, 90), (60, 120), (120, 180)]) == "0/2 1/2 0/2 0/1" && columns([]) == "" && columns([(0, 60), (0, 60), (0, 60)]) == "0/3 1/3 2/3", "side by side: \(columns([(0, 60), (30, 90), (60, 120), (120, 180)]))")
    check([TimeRange(0, 30), TimeRange(0, 60), TimeRange(0, 90)].map(\.length) == ["30m", "1h", "1h 30m"], "lengths")
}
