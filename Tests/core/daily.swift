import Foundation

func testDaily() {
    let day = Day("2026-12-10")! // Thursday
    check(day.week(startingOn: 2).map(\.text).first == "2026-12-07" && day.week(startingOn: 1).map(\.text).first == "2026-12-06", "weeks")
    check(Day("1999-01-01")!.week(startingOn: 2).first?.text == "1998-12-28" && Day("2026-12-13")!.week(startingOn: 2).last?.text == "2026-12-13", "weeks at the edges")
    check(day.fullName == "Thursday, 10 December 2026", "full name: \(day.fullName)")
    check(DailyNote.path(day) == "Daily/2026-12-10.md" && DailyNote.day(of: "Daily/2026-12-10.md") == day, "path")
    for no in ["Other/2026-12-10.md", "Daily/Notes.md", "Daily/x/2026-12-10.md", "2026-12-10.md", "Daily/"] { check(DailyNote.day(of: no) == nil, "not a day: \(no)") }

    // Times
    func lead(_ s: String, typed: Bool = false) -> String? { TimeRange.leading(s, isTyped: typed).map { $0.range.text + "|" + $0.rest } }
    check(lead("09:00–10:30 Read") == "09:00–10:30|Read" && lead("14:00 - 15:00 Torts") == "14:00–15:00|Torts" && lead("9:00 to 10:00 a") == "09:00–10:00|a", "ranges")
    check(lead("16:00 Review") == "16:00–17:00|Review" && lead("23:30 Late") == "23:30–23:59|Late" && lead("10:00-09:00 x") == "10:00–11:00|x", "no end, or a wrong one")
    for no in ["25:00 x", "9 x", "9am x", "09:00", "2 to 3 apples", "10:00–25:00 x", "2026-12-10 x"] { check(lead(no) == nil, "no time in \(no): \(lead(no) ?? "")") }
    check(lead("9am-10:30am Torts", typed: true) == "09:00–10:30|Torts" && lead("12 pm lunch", typed: true) == "12:00–13:00|lunch" && lead("12am x", typed: true) == "00:00–01:00|x", "typed times")
    for no in ["2 to 3 apples", "13pm x", "3 amps", "0am x"] { check(lead(no, typed: true) == nil, "no typed time in \(no)") }

    // Reading a note
    let note = "---\ndate: 2026-12-10\n---\n\n# Thursday\n\n## Schedule\n- [x] 13:00–14:00 Library\n- [ ] 09:00–10:30 *Torts* tutorial #law\n- 08:00 Lecture\n\n## Tasks\n- [ ] Summarise\n  - [ ] Inner\n- [x] Print\n- [ ] Call ⏰ 17:30\n- [ ] \n```\n- [ ] no\n```\n\n## Notes\n- 14:30 Met Ann\n### More\n- 15:00 And Bo\n- plain\n"
    let units = Array(note.utf16), read = DailyNote(units, path: "Daily/2026-12-10.md")
    check(read.blocks.map { "\($0.time.text) \($0.title)" } == ["08:00–09:00 Lecture", "09:00–10:30 Torts tutorial", "13:00–14:00 Library", "17:30–18:30 Call"], "schedule: \(read.blocks.map(\.title))")
    check(read.blocks[0].task == nil && read.blocks[2].task?.isClosed == true && read.tasks.map(\.fields.title) == ["Summarise", "Inner", "Print"], "tasks: \(read.tasks.map(\.fields.title))")

    // Adding
    func add(_ text: String, _ new: [String], _ section: DailyNote.Section) -> String { let u = Array(text.utf16); return String(decoding: TextEdit.apply([DailyNote.add(new, to: section, in: u)], to: u), as: UTF16.self) }
    let fresh = DailyNote.new(day)
    check(fresh == "---\ndate: 2026-12-10\n---\n\n# Thursday, 10 December 2026\n\n## Schedule\n\n## Tasks\n- [ ] \n\n## Notes\n", "the same new note as Reedlight's")
    let one = add(fresh, ["- [ ] Read"], .tasks)
    check(one.contains("## Tasks\n- [ ] Read\n\n## Notes\n"), "fills the empty box: \(one)")
    check(add(add(one, ["- [ ] a", "- [ ] b"], .tasks), ["- [ ] 09:00–10:00 L"], .schedule).contains("## Schedule\n- [ ] 09:00–10:00 L\n\n## Tasks\n- [ ] Read\n- [ ] a\n- [ ] b\n\n## Notes"), "adds at the end of a section")
    check(add("x\r\n", ["- [ ] a"], .tasks) == "x\r\n\r\n## Tasks\r\n- [ ] a\r\n" && add("", ["- [ ] a"], .tasks) == "## Tasks\n- [ ] a\n" && add("## Tasks", ["a"], .tasks) == "## Tasks\na", "makes a section")
    check(add("```\n## Tasks\n```\n", ["a"], .tasks).hasSuffix("```\n\n## Tasks\na\n"), "not inside code")
    check(DailyNote.line(for: " 9am Torts ") == ("- [ ] 09:00–10:00 Torts", .schedule) && DailyNote.line(for: "Read 📅 2026-12-11") == ("- [ ] Read 📅 2026-12-11", .tasks), "lines for what is typed")

    // Taking out
    func take(_ n: Int, _ text: String) -> (String, [String])? {
        let u = Array(text.utf16)
        return DailyNote.take(NoteFacts(u).tasks[n], from: u).map { (String(decoding: TextEdit.apply([$0.edit], to: u), as: UTF16.self), $0.lines) }
    }
    let taken = take(1, "- [ ] a\n  - [ ] b 📅 2026-12-10\n    - c\n  - [ ] d\ne")
    check(taken?.0 == "- [ ] a\n  - [ ] d\ne" && taken?.1 == ["- [ ] b 📅 2026-12-10", "  - c"], "with what is under it: \(String(describing: taken))")
    check(take(0, "- [ ] a")?.0 == "" && DailyNote.take(.init(mark: " ", text: "gone", line: 0, indent: 0), from: units) == nil, "the only line, and one that has gone")

    // Carrying over
    let old = DailyNote(Array("- [ ] 09:00 Meeting\n- [ ] summarise\n- [ ] New ⏫\n- [/] Half\n- [x] Done\n- [ ] New".utf16), path: "Daily/2026-12-09.md")
    check(read.unfinished(from: old).map(\.task.text) == ["New ⏫", "Half"], "only what is unfinished, once: \(read.unfinished(from: old).map(\.task.text))")
}
