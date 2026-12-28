import PDFKit
import UIKit

@MainActor func caret(_ note: NotePage, after words: String) {
    let place = (note.text.text as NSString).range(of: words)
    check(place.location != NSNotFound, "has \(words)")
    note.text.selectedRange = NSRange(location: NSMaxRange(place), length: 0)
}

/// The middle of some words, where a finger would go.
@MainActor func point(_ note: NotePage, on words: String) -> CGPoint {
    let view = note.text, place = (view.text as NSString).range(of: words)
    let glyphs = view.layoutManager.glyphRange(forCharacterRange: place, actualCharacterRange: nil), box = view.layoutManager.boundingRect(forGlyphRange: glyphs, in: view.textContainer)
    return CGPoint(x: box.midX + view.textContainerInset.left, y: box.midY + view.textContainerInset.top)
}

@MainActor func isHidden(_ note: NotePage, _ words: String) -> Bool {
    let place = (note.text.text as NSString).range(of: words).location
    return note.text.textStorage.attribute(.mdHidden, at: place, effectiveRange: nil) != nil || note.text.textStorage.attribute(.mdCollapsed, at: place, effectiveRange: nil) != nil
}

@MainActor func testStart(_ home: Home) async {
    await shoot("01-first")
    check(ThemeStore.shared.current.name == "Ragstone", "the Ragstone theme is the default")
    check(home.button.isHidden, "no Drawbridge without a folder")
    home.use(notes)
    await until("indexed") { home.indexer?.index.notes.count == 4 }
    await shoot("02-nothing-open")
    home.perform(.open("Torts/Duty.md", line: nil))
    await until("loaded") { home.notePage?.isLoaded == true }
    if let note = home.notePage { testCaret(note) }
    await shoot("03-note")
}

@MainActor func testNote(_ home: Home) async {
    guard let note = home.notePage else { return check(false, "a note is open") }
    let view = note.text
    check(isHidden(note, "**duty"), "marks are hidden while reading")
    check(view.act(at: point(note, on: "[ ]")), "a box can be tapped")
    await until("the task is saved") { onDisk("Torts/Duty.md").contains("- [x] Read the case") }
    check(!view.isFirstResponder, "a tap on a box brings up no keyboard")

    view.becomeFirstResponder()
    caret(note, after: "A **du")
    await pause()
    check(!isHidden(note, "**duty"), "marks show beside the caret")
    check(isHidden(note, "*neighbour"), "and only there")
    await shoot("04-keyboard")
    caret(note, after: "- One point")
    check(!note.textView(view, shouldChangeTextIn: view.selectedRange, replacementText: "\n"), "Return goes on with a list")
    view.insertText("Another")
    check(view.text.contains("- One point\n- Another\n"), "with the same mark")
    for _ in 0..<4 where view.text.contains("- Another") || view.text.contains("- \n") { view.undoManager?.undo(); await pause(0.1) }
    check(!view.text.contains("Another"), "typing can be undone")
    caret(note, after: "- One point")
    view.insertText(" [[Don")
    await pause()
    await shoot("05-suggests")
    note.tools.choose("Donoghue", from: view.selectedRange.location - 3)
    check(view.text.contains("[[Donoghue]]\n\t- A point"), "a note can be chosen for a link")
    view.wrap("**")
    check(view.text.contains("[[Donoghue]]****"), "bold")
    note.tools.insert(.line("## "))
    check(view.caretLine.text.hasPrefix("## One point"), "a line can be made a heading")
    view.changeLine(LineTools.toggleTask)
    check(view.caretLine.text.hasPrefix("- [ ] One point"), "and a task")
    view.resignFirstResponder()
    await until("saved") { onDisk("Torts/Duty.md") == view.text }

    check(view.act(at: point(note, on: "Donoghue")), "a link can be tapped")
    await until("followed") { home.shown == file("Cases/Donoghue.md") && home.notePage?.isLoaded == true }
    await pause()
    if let next = home.notePage { check(next.text.act(at: point(next, on: "Duty")), "and one with a heading") }
    await pause()
    check(home.shown == file("Torts/Duty.md") && view.contentOffset.y > 50, "goes to the heading")
    home.go(back: true)
    check(home.shown == file("Cases/Donoghue.md"), "Back")
    home.go(back: false)
    check(home.shown == file("Torts/Duty.md") && home.tabs.count == 2, "Forward, with no more tabs")
    check(view.act(at: point(note, on: "Outline")), "an embedded PDF can be tapped")
    await until("the PDF is open") { home.shown == file("Torts/Outline.pdf") && home.page?.view.subviews.contains { ($0 as? PDFView)?.document?.pageCount == 3 } == true }
    await shoot("06-pdf")

    // Something else changes the note, first with nothing unsaved here.
    home.show(file("Cases/Donoghue.md"))
    guard let other = home.notePage else { return check(false, "open") }
    try? "# Changed elsewhere\n".write(to: file("Cases/Donoghue.md"), atomically: true, encoding: .utf8)
    home.lookAgain()
    await until("reloaded") { other.text.text == "# Changed elsewhere\n" }
    try? "# Changed again\n".write(to: file("Cases/Donoghue.md"), atomically: true, encoding: .utf8)
    other.text.insertText("Mine ")
    other.save()
    await until("told of the conflict") { home.presentedViewController is UIAlertController }
    check(other.text.text == "# Changed again\n", "shows the other version")
    check(onDisk("Cases/Donoghue (conflict \(Day.today().text)).md").contains("Mine "), "and what was typed is in a copy")
    home.dismiss(animated: false)
    home.show(file("Long.md"))
    home.notePage?.show(line: 4 * 99)
    await until("scrolled") { (home.notePage?.text.contentOffset.y ?? 0) > 2_000 }
    await shoot("07-long")
}

@MainActor func testDrawbridge(_ home: Home) async {
    home.show(file("Torts/Duty.md"))
    home.openDrawbridge(on: .coffer)
    await pause(0.8)
    guard let sheet = home.drawbridge else { return check(false, "the Drawbridge opens") }
    check(sheet.titles.contains("Torts") && sheet.titles.contains("Long"), "Coffer lists the folder: \(sheet.titles)")
    sheet.perform(.fold("Torts"))
    await shoot("10-coffer")
    check(sheet.titles.contains("Duty"), "a folder opens")
    sheet.open(.file("Torts/Duty.md"))
    check(sheet.titles.contains("Rename…") && sheet.titles.contains("Delete…") && !sheet.titles.contains("Show in Finder"), "what can be done with a file: \(sheet.titles)")
    await shoot("11-file")
    sheet.back()
    sheet.show(.outline)
    check(sheet.titles.contains("Breach"), "Outline")
    await shoot("12-outline")
    sheet.show(.tasks)
    check(sheet.titles.contains("Email the tutor"), "Tasks: \(sheet.titles)")
    await shoot("13-tasks")
    if let task = home.indexer?.index.taskItems().first(where: { $0.fields.title == "Email the tutor" }) { sheet.perform(.change(task, .toggle(stamp: .today()))) }
    await until("checked off") { onDisk("Tasks.md").contains("- [x] Email the tutor") }
    sheet.show(.daily)
    sheet.perform(.addToDay("9am-10:30am Torts", .today()))
    await until("added") { onDisk(DailyNote.path(.today())).contains("09:00 - 10:30 Torts") || onDisk(DailyNote.path(.today())).contains("Torts") }
    await until("listed") { sheet.titles.contains("[Schedule  1]") }
    await shoot("14-daily")
    sheet.show(.properties)
    await shoot("15-properties")
    sheet.type("snail")
    check(sheet.titles.contains { $0.contains("Duty") }, "finds words in notes: \(sheet.titles)")
    sheet.field.becomeFirstResponder()
    await shoot("16-search")
    sheet.type(">")
    check(sheet.titles.contains("Settings…"), "commands: \(sheet.titles)")
    sheet.type("+Mabo")
    _ = sheet.textFieldShouldReturn(sheet.field)
    await until("a note is made beside the open one") { home.shown == file("Torts/Mabo.md") && home.notePage?.text.isFirstResponder == true }
    home.view.endEditing(true)
}

@MainActor func testFiles(_ home: Home) async {
    home.show(file("Torts/Duty.md"))
    home.move("Cases/Donoghue.md", into: "Torts/Week 1")
    await until("moved") { onDisk("Torts/Week 1/Donoghue.md") == "# Changed again\n" }
    check(onDisk("Cases/Donoghue.md") == "(missing)" && home.tabs.contains(file("Torts/Week 1/Donoghue.md")), "a moved file's tab follows it")
    home.openDrawbridge(on: .coffer)
    await pause(0.6)
    home.drawbridge?.dismiss(animated: false)
    home.showTabs()
    await shoot("20-tabs")
    home.dismiss(animated: false)
    let count = home.tabs.count
    home.close(file("Long.md"))
    check(home.tabs.count == count - 1 && home.shown == file("Torts/Duty.md"), "closes a tab")
    let next = Home()
    next.loadViewIfNeeded()
    next.use(notes)
    await pause()
    check(next.tabs == home.tabs && next.shown == home.shown, "tabs come back at the next launch")
    next.folder?.close()
    check(FileFinder(root: notes).file(at: "../secret.md") == nil, "nothing outside the folder")
}

@MainActor func testLooks(_ home: Home) async {
    home.showSettings()
    await shoot("30-settings")
    ThemeStore.shared.mode = .dark
    await shoot("31-settings-dark")
    home.dismiss(animated: false)
    home.show(file("Torts/Duty.md"))
    await shoot("32-dark")
    home.openDrawbridge(on: .daily)
    await pause(0.6)
    await shoot("33-dark-daily")
    ThemeStore.shared.mode = .system
}
