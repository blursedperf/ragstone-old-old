import AppKit

func testDrawbridge() throws {
    let drawbridge = main.drawbridge, field = drawbridge.view.field
    func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
    try Data("---\ntags: [law]\n---\nThe spade is by the **gate** wall. #garden/tools\n## End".utf8).write(to: file("Projects/Garden/Shed.md"))
    try Data("%PDF".utf8).write(to: file("Projects/Guide.pdf"))
    main.toggleDrawbridge(nil)
    check(!(CommandList.all.first { $0.id == "app:drawbridge" }.map { main.validateMenuItem(NSMenuItem(title: "", action: $0.action, keyEquivalent: "")) }!), "off until there is a folder")
    drawbridge.close()
    main.use(notes)
    main.usage.use(folder: "none")
    main.usage.use(folder: notes.path)
    wait(4) { main.indexer!.index.notes.count == 4 }
    _ = main.sidebar(open: file("Projects/Tools.md"))
    _ = main.sidebar(open: plan)
    let view = main.editor.textView
    window.makeFirstResponder(view)
    caret2(view, "Jobs")
    let place = view.selectedRange()

    // Opening
    main.toggleDrawbridge(nil)
    check(drawbridge.isOpen && drawbridge.selected == nil && drawbridge.titles.contains("Recent"), "opens on the Coffer: \(drawbridge.titles)")
    check(window.firstResponder === view && view.selectedRange() == place, "the caret stays in the note")
    let panel = field.window!
    check(panel.frame.maxY == window.convertToScreen(window.contentLayoutRect).maxY && abs(panel.frame.midX - window.frame.midX) <= 1, "under the title bar, in the middle")
    check((field.currentEditor() as? PrivateTextView)?.isFieldEditor == true, "typed in a hardened editor")

    // Searching
    drawbridge.type("tools")
    check(drawbridge.titles.prefix(2) == ["[Notes]", "Tools"] && drawbridge.titles.contains("Shed"), "notes: \(drawbridge.titles)")
    drawbridge.type("gate wal")
    check(drawbridge.titles.prefix(2) == ["[Notes]", "Shed"] && drawbridge.selected?.excerpt?.text == "The spade is by the gate wall. #garden/tools" && drawbridge.selected?.excerpt?.hits.count == 2, "text: \(String(describing: drawbridge.selected))")
    picture(panel, "13-drawbridge-text")
    drawbridge.type("gp")
    check(drawbridge.selected?.title == "Garden plan", "initials: \(drawbridge.titles)")
    drawbridge.type("guide")
    check(drawbridge.titles == ["[Files]", "Guide.pdf", "[New note]", "Create note “guide”"], "files and a new note: \(drawbridge.titles)")
    drawbridge.type("bold")
    check(drawbridge.titles.contains("Bold") && !drawbridge.titles.contains("Open or Close the Drawbridge"), "commands")
    drawbridge.type("\"spade is\" -roses")
    check(drawbridge.titles == ["[Notes]", "Shed"], "operators: \(drawbridge.titles)")

    // Moving, and stepping back
    func key(_ command: Selector) { _ = drawbridge.control(field, textView: PrivateTextView(), doCommandBy: command) }
    drawbridge.type("guide")
    key(#selector(NSResponder.moveDown(_:)))
    check(drawbridge.selected?.title == "Create note “guide”", "arrows step over headers")
    key(#selector(NSResponder.moveDown(_:)))
    check(drawbridge.selected?.title == "Create note “guide”", "and stop at the end")
    key(#selector(NSResponder.moveUp(_:)))
    key(#selector(NSResponder.moveUp(_:)))
    check(drawbridge.selected?.title == "Guide.pdf", "and at the start")
    drawbridge.type("#")
    check(drawbridge.titles == ["[Tags]", "#garden/tools", "#law", "[Folders]", "Projects", "Garden"], "tags and folders: \(drawbridge.titles)")
    drawbridge.accept()
    check(drawbridge.titles == ["[Notes tagged #garden/tools]", "Shed"], "a tag's notes: \(drawbridge.titles)")
    key(#selector(NSResponder.cancelOperation(_:)))
    check(drawbridge.titles.first == "[Tags]", "Escape leaves the list")
    key(#selector(NSResponder.cancelOperation(_:)))
    check(field.stringValue.isEmpty && drawbridge.isOpen, "then clears")
    key(#selector(NSResponder.cancelOperation(_:)))
    check(!drawbridge.isOpen && view.selectedRange() == place, "then closes")

    // Choosing
    drawbridge.open(over: window, typing: "/")
    check(drawbridge.titles == ["[Headings]", "Garden plan", "Jobs"], "headings: \(drawbridge.titles)")
    drawbridge.type("/job")
    drawbridge.accept()
    check(!drawbridge.isOpen && (view.string as NSString).substring(from: view.selectedRange().location).hasPrefix("## Jobs"), "goes to a heading")
    drawbridge.open(over: window, typing: "spade")
    drawbridge.accept()
    let shed = main.editor.textView
    check(main.editor.note == file("Projects/Garden/Shed.md") && (shed.string as NSString).substring(from: shed.selectedRange().location).hasPrefix("The spade") && window.firstResponder === shed, "goes to the line")
    drawbridge.open(over: window, typing: "tools")
    drawbridge.accept(inserting: true)
    check(shed.string.contains("[[Tools]]The spade"), "Shift-Return links: \(shed.string)")
    shed.setSelectedRange((shed.string as NSString).range(of: "spade"))
    drawbridge.open(over: window, typing: ">bold")
    drawbridge.accept()
    check(shed.string.contains("The **spade**"), "commands act on the note")
    drawbridge.open(over: window, typing: ">")
    check(drawbridge.titles.prefix(2) == ["[Used lately]", "Bold"] && drawbridge.titles.contains("[File]") && !drawbridge.titles.contains("Save Tab 1"), "every command")
    picture(panel, "14-drawbridge-commands")
    drawbridge.type("+a/b")
    check(drawbridge.titles.count == 2 && drawbridge.selected?.icon == "exclamationmark.triangle", "refuses bad names")
    drawbridge.type("+tools")
    check(drawbridge.titles == ["[New note]", "Tools", "Create note “tools”"], "says it exists")
    drawbridge.type("+Fresh")
    drawbridge.accept()
    check(main.editor.note == file("Projects/Garden/Fresh.md") && fm.fileExists(atPath: file("Projects/Garden/Fresh.md").path), "makes a note beside this one")
    drawbridge.open(over: window, typing: "#garden")
    key(#selector(NSResponder.moveDown(_:)))
    drawbridge.accept()
    check((sidebar.outline.item(atRow: sidebar.outline.selectedRow) as? FileNode)?.url.lastPathComponent == "Garden" && window.firstResponder === sidebar.outline, "shows a folder")
    drawbridge.open(over: window, typing: "?theme")
    check(drawbridge.isOpen, "shortcuts")
    drawbridge.type("?bold")
    check(drawbridge.titles == ["[Format]", "Bold"] && drawbridge.selected?.keys == "⌘B", "shortcuts: \(drawbridge.titles)")

    // Long groups, and changes while it is open
    for n in 0..<9 { try Data("lantern".utf8).write(to: file("L\(n).md")) }
    drawbridge.type("lantern")
    wait(4) { drawbridge.titles.contains("Show all 9") }
    check(drawbridge.titles.count == 1 + 6 + 1 + 2, "a few of each: \(drawbridge.titles)")
    for _ in 0..<6 { key(#selector(NSResponder.moveDown(_:))) }
    drawbridge.accept()
    check(drawbridge.titles.count == 10, "then all: \(drawbridge.titles)")
    check(main.sidebar(open: plan), "back to the plan")
    drawbridge.type("g")
    window.setContentSize(NSSize(width: 700, height: 500))
    spin(0.1)
    check(panel.frame.width <= window.frame.width - 32, "fits a small window: \(panel.frame.width)")
    let clock = ContinuousClock()
    let time = clock.measure { for t in ["g", "ga", "gar", "gard", "garde"] { drawbridge.type(t) } } / 5
    print("drawbridge: \(time) for each key")
    check(time < .milliseconds(100), "typing speed")
    drawbridge.close()
}

private func caret2(_ view: NSTextView, _ needle: String) {
    view.setSelectedRange(NSRange(location: (view.string as NSString).range(of: needle).location, length: 0))
}

private func picture(_ panel: NSWindow, _ name: String) {
    spin(0.1)
    let content = panel.contentView!
    content.layoutSubtreeIfNeeded()
    let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
    content.cacheDisplay(in: content.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: scratch.appendingPathComponent(name + ".png"))
}
