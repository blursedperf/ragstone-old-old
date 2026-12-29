import AppKit

/// Makes the pictures for the website, from notes made up for them. Run by hand: build/test/ui-tests build/test site
func testSitePictures() throws {
    let coffer = scratch.appendingPathComponent("Law"), today = Day.today()
    func write(_ path: String, _ text: String) throws {
        let url = coffer.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    try write("Essays/Native title.md", """
    ---
    aglc: true
    ---
    # Native title after *Mabo*

    The High Court rejected *terra nullius* and recognised that native title survived the Crown’s acquisition of sovereignty.[^1] Parliament then enacted a scheme for claims to be determined.[^2]

    ## Pastoral leases

    A pastoral lease does not necessarily give exclusive possession.[^3] Where rights conflict, those of the pastoralist prevail.

    | Case | Year | Held |
    |------|------|------|
    | *Mabo* | 1992 | Native title recognised |
    | *Wik* | 1996 | It can coexist with a lease |

    [^1]: *Mabo v Queensland [No 2]* (1992) 175 CLR 1.
    [^2]: Native Title Act 1993 (Cth) s 223.
    [^3]: *Wik Peoples v Queensland* (1996) 187 CLR 1.

    """)
    for name in ["Torts/Donoghue v Stevenson", "Torts/Duty of care", "Contract/Offer and acceptance", "Contract/Estoppel", "Reading list"] { try write(name + ".md", "# \((name as NSString).lastPathComponent)\n") }
    let work = [("Read Wik", "to do", "[land]", today + 2), ("Moot outline", "to do", "[advocacy]", today + 6), ("Problem question 2", "to do", "[torts, duty]", today + 9), ("Native title essay", "doing", "[land]", today + 4),
                ("Contract notes", "doing", "[contract]", today + 1), ("Case brief: Donoghue", "done", "[torts]", today + -2), ("Tutorial 3", "done", "[contract]", today + -4)]
    for (name, status, topics, due) in work { try write("Work/\(name).md", "---\nstatus: \(status)\ntopics: \(topics)\ndue: \(due.text)\n---\n# \(name)\n") }
    try write("Work/Assessments.base", "views:\n  - type: kanban\n    name: Assessments\n    filters:\n      and:\n        - file.inFolder(\"Work\")\n    groupBy:\n      property: note.status\n      direction: ASC\n    order: [file.name, note.due, note.topics]\n")
    try write(DailyNote.path(today), "## Schedule\n- [x] 09:00–10:30 Torts lecture\n- [ ] 11:00–12:00 Read Wik\n- 12:30–13:15 Lunch\n- [ ] 14:00–16:00 Native title essay\n\n## Tasks\n- [x] Print the reading guide\n- [ ] Book a study room\n- [/] Draft the moot outline\n- [ ] Return library books\n\n## Notes\n- 08:40 Ask about **pinpoints** for reports with paragraph numbers\n")

    ThemeStore.shared = ThemeStore(defaults: Session.defaults, bundled: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes"), imported: nil)
    main.window!.setContentSize(NSSize(width: 1180, height: 760))
    main.use(coffer)
    wait(5) { main.indexer!.index.notes.count >= 14 }
    PlannerController.Mode.saved = .day
    let essay = coffer.appendingPathComponent("Essays/Native title.md"), board = coffer.appendingPathComponent("Work/Assessments.base")
    for mode in [ThemeStore.Mode.light, .dark] {
        ThemeStore.shared.mode = mode
        _ = main.open(essay)
        main.drawbridge.move(to: .left)
        main.drawbridge.show(.coffer)
        wait(5) { main.editor.cites.latest != nil }
        let view = main.editor.textView
        window.makeFirstResponder(view)
        view.setSelectedRange(NSRange(location: (view.string as NSString).range(of: "determined.[^2]").upperBound, length: 0))
        main.jumpFootnote(nil)
        spin(0.4)
        snap("write-\(mode == .light ? "light" : "dark")")
        main.closeFootnotes(nil)
        main.drawbridge.move(to: .top)
        main.openPlanner(nil)
        spin(0.3)
        snap("plan-\(mode == .light ? "light" : "dark")")
        _ = main.open(board)
        spin(0.4)
        snap("board-\(mode == .light ? "light" : "dark")")
    }
}
