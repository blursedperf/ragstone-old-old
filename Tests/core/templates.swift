import Foundation

func testTemplatesCore() {
    let day = Day("2026-11-26")!
    func write(_ format: String) -> String { DatePattern(format).text(day, time: 9 * 3600 + 5 * 60 + 7) }
    check(write("YYYY-MM-DD") == "2026-11-26" && write("dddd D MMMM YYYY") == "Thursday 26 November 2026" && write("ddd D MMM, HH:mm:ss") == "Thu 26 Nov, 09:05:07" && write("D/M/YY H") == "26/11/26 9", "writes dates: \(write("ddd D MMM, HH:mm:ss"))")
    for format in ["YYYY-MM-DD", "YYYY/MM/YYYY-MM-DD", "D MMMM YYYY", "dddd, D MMM YYYY", "YYMMDD", "YYYY/MMMM/DD (ddd)"] {
        let pattern = DatePattern(format)
        check((0..<400).allSatisfy { pattern.day(pattern.text(day + $0)) == day + $0 }, "reads back \(format)")
        check(DailyStyle.isUsable(format), "usable: \(format)")
    }
    for bad in ["YYYY-MM", "MMMM", "", "DD", "YYYY:MM:DD", "YYYY//MM-DD", "../YYYY-MM-DD"] { check(!DailyStyle.isUsable(bad), "not usable: \(bad)") }
    check(DatePattern("dddd D MMMM YYYY").day("Friday 26 November 2026") == nil && DatePattern("YYYY-MM-DD").day("2026-02-30") == nil && DatePattern("YYYY-MM-DD").day("x2026-11-26") == nil, "not days")

    var parts = DateComponents(year: 2026, month: 11, day: 26, hour: 9, minute: 5, second: 7)
    parts.calendar = .current
    func fill(_ s: String) -> String { Template.filled(s, title: "Smith v Jones", day: day, now: parts.date!) }
    check(fill("# {{title}}\n{{date}} {{ time }}\n{{date:D MMMM}} {{time:H.mm}}\n{{cursor}}\n{{other}}") == "# Smith v Jones\n2026-11-26 09:05\n26 November 9.05\n\(SlashMenu.caret)\n{{other}}", "fills in: \(fill("{{date:D MMMM}} {{ time }}"))")
    check(fill("{{day}}, {{yesterday}}, {{Tomorrow}}") == "Thursday, 26 November 2026, 2026-11-25, 2026-11-27", "days near it")
    check(fill("{{cursor}}a{{cursor}}") == "\(SlashMenu.caret)a" && Template.placed("é\(SlashMenu.caret)b") == ("éb", 1), "one caret")
    let split = Template.split("---\ntype: case # kept\ntags: [a]\nmap:\n  x: 1\n---\n\n# Body\n")
    check(split.body == "# Body\n" && split.properties?.entries.count == 3 && Template.split("a\n---\n").properties == nil, "splits: \(split)")
    let own = PropertyBlock(["type: mine", ""])
    check(own.adding(split.properties!).lines == ["type: mine", "tags: [a]", "map:", "  x: 1", ""], "adds those it lacks: \(own.adding(split.properties!).lines)")
    check(SlashMenu.matches("templ", in: SlashMenu.items() + SlashMenu.templates(["Templates/Essay.md"])).first?.name == "Essay", "in the / menu")

    // Days kept another way
    DailyNote.style = DailyStyle(folder: "Log/Days", format: "YYYY/MM/D MMMM YYYY", template: "", schedule: "# Plan", tasks: "## To do", notes: "### Notes")
    defer { DailyNote.style = DailyStyle() }
    let path = DailyNote.path(day), new = DailyNote.new(day)
    check(path == "Log/Days/2026/11/26 November 2026.md" && DailyNote.day(of: path) == day && DailyNote.day(of: "Daily/2026-11-26.md") == nil, "its path: \(path)")
    check(new.hasSuffix("# Plan\n\n## To do\n- [ ] \n\n### Notes\n"), "its headings: \(new)")
    let units = Array(new.utf16), added = String(decoding: TextEdit.apply([DailyNote.add(["- [ ] 09:00–10:00 L"], to: .schedule, in: units)], to: units), as: UTF16.self)
    check(added.contains("# Plan\n- [ ] 09:00") || added.contains("### Notes\n- [ ] 09:00"), "adds under them: \(added)")
    check(DailyNote.new(day, from: "# {{title}}\n[[{{yesterday}}]] {{cursor}}x") == "# 26 November 2026\n[[25 November 2026]] x", "from a template: \(DailyNote.new(day, from: "# {{title}}\n[[{{yesterday}}]] {{cursor}}x"))")
    DailyNote.style.folder = ""
    check(DailyNote.path(day) == "2026/11/26 November 2026.md" && DailyNote.day(of: DailyNote.path(day)) == day, "at the top")
}
