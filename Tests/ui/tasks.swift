import AppKit

func testTasks() throws {
    let drawbridge = main.drawbridge, field = drawbridge.view.field, today = Day.today()
    func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
    func text(_ path: String) -> String { (try? String(contentsOf: file(path), encoding: .utf8)) ?? "" }
    func key(_ command: Selector) { _ = drawbridge.control(field, textView: PrivateTextView(), doCommandBy: command) }
    let down = #selector(NSResponder.moveDown(_:)), left = #selector(NSResponder.moveLeft(_:)), right = #selector(NSResponder.moveRight(_:))
    func pick(_ title: String) {
        drawbridge.show(keeping: drawbridge.titles.firstIndex(of: title) ?? -1)
        check(drawbridge.selected?.title == title, "finds \(title) in \(drawbridge.titles)")
    }
    func space() {
        field.window!.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: field.window!.windowNumber, context: nil,
                                                 characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)!)
    }
    let marks = "# Marks\n- [ ] To do\n- [/] Half done\n- [x] Finished\n- [-] Called off\n1. [ ] Numbered, and long enough to go on to a second line so that its indent can be seen in the picture of it\n2. [x] Also numbered\n- [?] Left as typed\n\nlast"
    try Data(marks.utf8).write(to: file("Marks.md"))
    try Data("- [ ] Late essay 📅 \((today + -2).text) ⏫ #law\n- [ ] Read *Mabo* 📅 \(today.text) ⏰ 14:00\n- [/] Moot 📅 \((today + 1).text)\n".utf8).write(to: file("Projects/Law.md"))
    main.use(notes)
    wait(4) { main.indexer!.index.tasks().count == 12 }

    // Boxes in a note
    _ = main.sidebar(open: file("Marks.md"))
    let view = main.editor.textView
    view.setSelectedRange(NSRange(location: marks.utf16.count, length: 0))
    spin()
    func box(_ n: Int) -> (String?, NSPoint) {
        // As drawing does between clicks. Until then, places below a change are only estimates.
        view.layoutManager!.ensureLayout(for: view.textContainer!)
        let line = (marks as NSString).range(of: marks.components(separatedBy: "\n")[n]).location
        let at = line + (marks as NSString).substring(from: line).utf16.firstIndex(of: 91)!.utf16Offset(in: marks) + 1
        let r = view.layoutManager!.boundingRect(forGlyphRange: NSRange(location: view.layoutManager!.glyphIndexForCharacter(at: at), length: 1), in: view.textContainer!)
        return (view.textStorage!.attribute(.mdSubstitute, at: at, effectiveRange: nil) as? String, NSPoint(x: r.midX + view.textContainerOrigin.x, y: r.midY + view.textContainerOrigin.y))
    }
    check((1...7).map { box($0).0 } == ["☐", "⧄", "☑", "☒", "☐", "☑", nil], "a box for each mark")
    snap("17-marks")
    check(view.toggleCheckbox(at: box(2).1) && view.toggleCheckbox(at: box(4).1) && view.toggleCheckbox(at: box(5).1), "boxes can be clicked")
    check(view.string.contains("- [x] Half done\n") && view.string.contains("- [ ] Called off\n") && view.string.contains("1. [x] Numbered"), "clicks: \(view.string)")
    let end = (view.string as NSString).range(of: "2. [x] Also numbered")
    view.setSelectedRange(NSRange(location: NSMaxRange(end), length: 0))
    view.insertNewline(nil)
    check(view.string.contains("Also numbered\n3. [ ] \n"), "a numbered task goes on: \(view.string)")
    view.string = "x"
    view.didChangeText()
    check(main.editor.save(), "saves")
    wait(4) { main.indexer!.index.tasks().count == 5 }

    // The slab
    main.showTasks(nil)
    let start = ["Open tasks", "Add a task", "[Overdue  1]", "Late essay", "[Today  1]", "Read Mabo", "[Tomorrow  1]", "Moot", "[No date  1]", "Buy compost"]
    check(drawbridge.titles == start, "tasks: \(drawbridge.titles)")
    check(field.window!.isVisible, "shows")
    for _ in 0..<3 { key(down) }
    check(drawbridge.selected?.detail == "2 days overdue · high priority · #law · Law", "detail: \(drawbridge.selected?.detail ?? "")")
    shot(field.window!, "18-tasks")

    // Checking off a note that is not open
    space()
    wait(4) { !drawbridge.titles.contains("Late essay") }
    check(text("Projects/Law.md").hasPrefix("- [x] Late essay 📅 \((today + -2).text) ⏫ #law ✅ \(today.text)\n") && field.stringValue.isEmpty, "Space checks off: \(text("Projects/Law.md"))")
    check(drawbridge.selected?.title == "Read Mabo", "goes on to the next: \(drawbridge.selected?.title ?? "none")")

    // Actions
    key(right)
    check(drawbridge.titles.prefix(4) == ["[Read Mabo]", "Check off", "In progress", "Cancel"] && drawbridge.selected?.title == "Check off", "actions: \(drawbridge.titles)")
    shot(field.window!, "19-task-actions")
    pick("Due another day")
    drawbridge.accept()
    check(drawbridge.titles.first == "[Due]" && drawbridge.titles.count == 16, "days: \(drawbridge.titles)")
    key(left)
    check(drawbridge.selected?.title == "Due another day", "left goes back a list")
    pick("Due tomorrow")
    drawbridge.accept()
    wait(4) { text("Projects/Law.md").contains("Read *Mabo* 📅 \((today + 1).text) ⏰ 14:00") }
    wait(4) { drawbridge.titles.contains("[Tomorrow  2]") }
    check(drawbridge.titles.contains("[Tomorrow  2]") && !drawbridge.titles.contains("Due today"), "a new date: \(drawbridge.titles)")

    // Going to one, and changing it in its tab
    pick("Moot")
    drawbridge.accept()
    let open = main.editor.textView
    check(!drawbridge.isOpen && main.content.file == file("Projects/Law.md") && open.selectedRange().location == open.string.utf16.count - 1, "goes to the end of its line")
    main.showTasks(nil)
    pick("Moot")
    space()
    check(open.string.contains("- [x] Moot 📅 \((today + 1).text) ✅ \(today.text)\n") && text("Projects/Law.md") == open.string, "changes the tab and saves: \(open.string)")
    check(!drawbridge.isOpen || open.selectedRange().location == open.string.utf16.count - 1, "the caret stays at the end")
    open.undoManager!.undo()
    check(open.string.contains("- [/] Moot"), "can be undone")
    check(main.editor.save(), "saves")

    // Adding
    wait(4) { drawbridge.titles.contains("Moot") }
    pick("Add a task")
    drawbridge.accept()
    check(field.stringValue == "!" && drawbridge.titles == ["[New task]", "Type the new task"], "asks for it: \(drawbridge.titles)")
    drawbridge.type("!Post letter")
    check(drawbridge.titles.count == 6 && drawbridge.selected?.title == "Add “Post letter”", "offers dates: \(drawbridge.titles)")
    key(down)
    drawbridge.accept()
    wait(4) { drawbridge.titles.contains("Post letter") }
    check(text("Tasks.md") == "- [ ] Post letter 📅 \(today.text)\n" && drawbridge.isOpen && drawbridge.slab == .tasks, "makes the note: \(text("Tasks.md"))")
    drawbridge.type("!Second")
    drawbridge.accept()
    wait(4) { drawbridge.titles.contains("Second") }
    check(text("Tasks.md").hasSuffix("\n- [ ] Second\n"), "adds below")

    // What is shown
    pick("Open tasks")
    drawbridge.accept()
    check(drawbridge.titles.prefix(4) == ["[Show]", "Open tasks", "Done tasks", "All tasks"] && drawbridge.titles.suffix(2) == ["All folders", "Projects"], "choices: \(drawbridge.titles)")
    pick("Done tasks")
    drawbridge.accept()
    check(drawbridge.titles.first == "Done tasks" && drawbridge.titles.contains("Late essay") && drawbridge.selected?.title == "Done tasks", "done: \(drawbridge.titles)")
    shot(field.window!, "20-done")
    drawbridge.accept(); pick("By note"); drawbridge.accept()
    check(TaskView.saved(in: Session.defaults).grouping == .note && drawbridge.titles.contains("[Projects/Law  1]"), "grouping is kept: \(drawbridge.titles)")
    drawbridge.accept(); pick("Open tasks"); drawbridge.accept()
    try Data((0..<60).map { "- [ ] Many \($0)\n" }.joined().utf8).write(to: file("Many.md"))
    main.indexer!.refresh()
    wait(4) { drawbridge.titles.contains("[Many  60]") }
    pick("Show all 60")
    drawbridge.accept()
    check(drawbridge.titles.contains("Many 59") && !drawbridge.titles.contains("Show all 60"), "shows a long group whole")
    drawbridge.type("a b")
    space()
    check(!drawbridge.space(), "Space is only a space while typing")
    drawbridge.show(.coffer)
    drawbridge.close()
}
