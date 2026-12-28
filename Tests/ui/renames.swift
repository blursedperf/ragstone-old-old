import AppKit

func testRenames() throws {
    let folder = scratch.appendingPathComponent("Renames")
    func file(_ path: String) -> URL { folder.appendingPathComponent(path) }
    try fm.createDirectory(at: file("Sub"), withIntermediateDirectories: true)
    try Data("\u{FEFF}Closed [[Old]]\r\nend".utf8).write(to: file("Closed.md"))
    try Data("Open [[Old|x]] and [[Old]] end".utf8).write(to: file("Open.md"))
    try Data("me [[Old]]".utf8).write(to: file("Old.md"))
    try Data("nothing".utf8).write(to: file("Sub/Plain.md"))
    main.use(folder)
    _ = main.sidebar(open: file("Open.md"))
    let editor = main.editor, view = editor.textView
    window.makeFirstResponder(view)
    view.setSelectedRange(NSRange(location: (view.string as NSString).range(of: " end").location, length: 0))
    let untouched = Fingerprint(file("Sub/Plain.md"))

    // Through the sidebar, as a person would.
    func rename(_ from: String, to name: String) {
        let outline = sidebar.outline
        let row = (0..<outline.numberOfRows).first { (outline.item(atRow: $0) as! FileNode).url.path == file(from).path }!
        outline.selectRowIndexes([row], byExtendingSelection: false)
        sidebar.renameItem(nil)
        (outline.view(atColumn: 0, row: row, makeIfNecessary: false) as! NSTableCellView).textField!.currentEditor()!.string = name
        window.makeFirstResponder(outline)
    }
    rename("Old.md", to: "New")
    main.linkUpdater.wait()
    wait(2) { view.string.contains("New") }
    check(try Data(contentsOf: file("Closed.md")) == Data("\u{FEFF}Closed [[New]]\r\nend".utf8), "a closed note is updated, and nothing else in it")
    check(view.string == "Open [[New|x]] and [[New]] end", "an open note is updated: \(view.string)")
    check((view.string as NSString).substring(from: view.selectedRange().location) == " end", "the caret stays put")
    check(main.tabs.tabs.first { $0.file == file("New.md") }?.editor.textView.string == "me [[New]]", "a note's links to itself")
    check(Fingerprint(file("Sub/Plain.md")) == untouched, "other notes are not written")
    wait(3) { disk(file("Open.md")).contains("New") }
    check(disk(file("Open.md")) == view.string && !editor.isDirty, "the open note saves")
    spin(0.5)
    check(view.textStorage!.attribute(.underlineStyle, at: (view.string as NSString).range(of: "New]] end").location, effectiveRange: nil) == nil, "the link is not shown as missing")

    // Two in a row, and back again.
    rename("New.md", to: "Third")
    rename("Third.md", to: "Old")
    main.linkUpdater.wait()
    wait(2) { view.string.contains("Old") }
    check(disk(file("Closed.md")).contains("[[Old]]") && view.string == "Open [[Old|x]] and [[Old]] end", "quick renames follow on: \(view.string) \(disk(file("Closed.md")))")
    check(main.tabs.saveAll(), "saves")
}
