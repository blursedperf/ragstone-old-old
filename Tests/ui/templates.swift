import AppKit

/// Templates, new notes from them, and how notes for days are kept.
func testTemplates() throws {
    func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
    func put(_ text: String, _ path: String) throws {
        try fm.createDirectory(at: file(path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file(path))
    }
    try put("---\ntype: essay\ntags: [law]\n---\n\n## Thesis\n\n{{cursor}}\n\n## About {{title}}\n", "Templates/Essay.md")
    try put("# {{title}}\n\nAfter [[{{yesterday}}]]\n\n## Plan\n\n## To do\n\n## Notes\n", "Templates/Days/Day.md")
    try put("---\ntype: mine\n---\nFirst\n", "Work.md")
    main.use(notes)
    wait(4) { main.tabs.finder!.templates().count == 2 }
    check(main.tabs.finder!.templates() == ["Templates/Days/Day.md", "Templates/Essay.md"], "found: \(main.tabs.finder!.templates())")

    // Into a note
    _ = main.open(file("Work.md"))
    let page = main.editor, text = page.textView, slash = page.slash
    window.makeFirstResponder(text)
    text.setSelectedRange(NSRange(location: text.string.utf16.count - 1, length: 0))
    spin()
    let was = text.string
    main.insertTemplate(nil)
    check(slash.isOpen && slash.matches.map(\.name) == ["Day", "Essay"], "only templates: \(slash.matches.map(\.name))")
    snap("90-insert")
    for panel in window.childWindows ?? [] { shot(panel, "91-list") }
    text.insertText("ess", replacementRange: text.selectedRange())
    check(slash.matches.map(\.name) == ["Essay"], "found by name")
    spin()
    text.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    spin()
    check(text.string == "---\ntype: mine\ntags: [law]\n---\nFirst\n\n## Thesis\n\n\n\n## About Work\n", "put in, with the properties it lacked: \(text.string)")
    check((text.string as NSString).substring(to: text.selectedRange().location).hasSuffix("## Thesis\n\n"), "the caret is at {{cursor}}")
    text.undoManager!.undo()
    spin()
    check(text.string.hasPrefix(was.dropLast()) && !text.string.contains("Thesis"), "one undo: \(text.string)")
    text.setSelectedRange(NSRange(location: text.string.utf16.count, length: 0))
    text.insertText("\n/", replacementRange: text.selectedRange())
    check(slash.matches.count == SlashMenu.items().count + 2, "the / menu has everything again")
    text.doCommand(by: #selector(NSResponder.cancelOperation(_:)))

    // Saving one
    main.saveTemplate("Short", "Dear {{title}}")
    check(disk(file("Templates/Short.md")) == "Dear {{title}}", "saved")
    wait(4) { main.tabs.finder!.templates().count == 3 }

    // New notes
    main.newNote(nil)
    spin()
    check(window.attachedSheet != nil, "asks for a name")
    if let sheet = window.attachedSheet { shot(sheet, "92-new-note") }
    window.endSheet(window.attachedSheet!, returnCode: .alertSecondButtonReturn)
    spin()
    let sheet = NewNoteSheet(folders: ["", "Projects"], in: "Projects", templates: main.tabs.finder!.templates(), choosing: true)
    check(sheet.choice == .init(name: "", folder: "Projects", source: .note("Templates/Days/Day.md")), "what it starts on: \(sheet.choice)")
    main.makeNote(.init(name: "Mabo", folder: "Projects", source: .note("Templates/Essay.md")))
    check(disk(file("Projects/Mabo.md")) == "---\ntype: essay\ntags: [law]\n---\n\n## Thesis\n\n\n\n## About Mabo\n" && main.editor.note == file("Projects/Mabo.md"), "made from a template")
    check((main.editor.textView.string as NSString).substring(to: main.editor.textView.selectedRange().location).hasSuffix("## Thesis\n\n"), "with the caret where it says")
    main.makeNote(.init(name: "Brief", folder: "", source: .builtIn(0)))
    check(disk(file("Brief.md")).contains("# Brief\n\n## Facts"), "one built in")
    main.makeNote(.init(name: "Work", folder: "", source: .builtIn(0)))
    check(main.editor.note == file("Work.md") && !disk(file("Work.md")).contains("Facts"), "one there already is opened as it is")

    // Notes for days, kept another way
    FolderSettings.change { $0.daily = DailyStyle(folder: "Log", format: "YYYY/D MMMM YYYY", template: "Templates/Days/Day.md", schedule: "## Plan", tasks: "## To do", notes: "## Notes") }
    let today = Day.today()
    main.open(today)
    let path = DailyNote.path(today)
    check(path.hasPrefix("Log/20") && main.editor.note == file(path) && disk(file(path)).contains("## To do"), "made there from the template: \(path)")
    main.add("9am-10am Torts", to: today)
    main.add("Read Mabo", to: today)
    let day = main.editor.textView.string
    check(day.contains("## Plan\n- [ ] 09:00–10:00 Torts\n") && day.contains("## To do\n- [ ] Read Mabo\n"), "plans go under its headings: \(day)")
    main.move("Templates", into: "Projects")
    check(FolderSettings.current.templates == "Projects/Templates" && DailyNote.style.template == "Projects/Templates/Days/Day.md", "follows the folder: \(FolderSettings.current)")
    main.use(notes)
    check(DailyNote.style.folder == "Log" && FolderSettings.current.templates == "Projects/Templates", "remembered")

    // Settings
    let settings = DailyNotesPage { main }
    let panel = NSWindow(contentViewController: settings)
    settings.viewWillAppear()
    spin()
    shot(panel, "93-settings")
    check(DailyNotesPage.heading("Plan") == "## Plan" && DailyNotesPage.heading("# Plan ") == "# Plan" && DailyNotesPage.heading("##") == nil, "headings as typed")
    check(FolderSettings.folder(" /a/ b /") == "a/b" && FolderSettings.folder("../x") == nil && FolderSettings.folder("") == "", "folders as typed")
}
