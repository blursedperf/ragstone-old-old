import AppKit

func testLinks() throws {
    let folder = scratch.appendingPathComponent("Linked")
    func file(_ path: String) -> URL { folder.appendingPathComponent(path) }
    try fm.createDirectory(at: file("Sub"), withIntermediateDirectories: true)
    let long = (1...80).map { "Line \($0)" }.joined(separator: "\n")
    let text = "Go to [[Deep note]], [[deep NOTE|label]], [[Nowhere]], [[Deep note#The *end*]] or [[#Here]].\n\(long)\n## Here\nlast"
    try Data(text.utf8).write(to: file("Start.md"))
    try Data("# Deep\n\(long)\n## The *end*\n\(long)".utf8).write(to: file("Sub/Deep note.md"))
    try Data("a".utf8).write(to: file("Twin.md"))
    try Data("b".utf8).write(to: file("Sub/Twin.md"))
    main.use(folder)
    let tabs = main.tabs
    check(main.open(file("Start.md")), "opens")
    let start = main.editor
    func view() -> EditorTextView { main.editor.textView }
    func at(_ needle: String) -> Int { (start.textView.string as NSString).range(of: needle).location }
    func attribute(_ key: NSAttributedString.Key, _ needle: String) -> Any? { start.textView.textStorage!.attribute(key, at: at(needle), effectiveRange: nil) }
    func point(_ needle: String) -> NSPoint {
        let v = start.textView, r = v.layoutManager!.boundingRect(forGlyphRange: NSRange(location: v.layoutManager!.glyphIndexForCharacter(at: at(needle)), length: 1), in: v.textContainer!)
        return NSPoint(x: r.midX + v.textContainerOrigin.x, y: r.midY + v.textContainerOrigin.y)
    }

    // Looks
    check(attribute(.underlineStyle, "Nowhere") != nil && attribute(.underlineStyle, "label") == nil, "missing links look different")
    check((attribute(.mdLink, "label") as? LinkMark)?.target == "deep NOTE", "a label keeps its target")
    window.makeFirstResponder(start.textView)
    start.textView.setSelectedRange(NSRange(location: at("last"), length: 0))
    spin()
    check(start.textView.link(at: point("label"), command: false) == "deep NOTE", "a click follows")
    start.textView.setSelectedRange(NSRange(location: at("label") + 2, length: 0))
    spin()
    check(start.textView.link(at: point("label"), command: false) == nil && start.textView.link(at: point("label"), command: true) != nil, "needs Command in the link being edited")
    snap("11-links")

    // Markdown links
    start.textView.setSelectedRange(NSRange(location: at("last"), length: 0))
    start.textView.insertText("[deep](Sub/Deep%20note.md#the-end) [none](No.md) [web](https://a.b) ", replacementRange: NSRange(location: at("Line 1"), length: 0))
    start.textView.setSelectedRange(NSRange(location: at("last"), length: 0))
    spin()
    check(start.textView.link(at: point("deep]("), command: false) == NoteLink(name: "Sub/Deep note.md", heading: "the-end"), "a Markdown link can be clicked")
    check(attribute(.underlineStyle, "none](") != nil && attribute(.underlineStyle, "deep](") == nil && attribute(.mdLink, "web](") == nil, "missing notes look different, and web addresses are left alone")

    // Following
    main.follow("deep note")
    check(main.content.file == file("Sub/Deep note.md") && tabs.tabs.count == 2, "opens a note in another folder, in its own tab")
    tabs.select(0)
    main.follow("Deep note#the end")
    check(tabs.tabs.count == 2 && tabs.selected == 1, "goes to the tab that is open")
    spin()
    let v = view(), caret = v.selectedRange().location
    check((v.string as NSString).substring(from: caret).hasPrefix("## The *end*"), "goes to the heading")
    let headingRect = v.layoutManager!.boundingRect(forGlyphRange: NSRange(location: v.layoutManager!.glyphIndexForCharacter(at: caret + 4), length: 1), in: v.textContainer!)
    check(v.visibleRect.contains(NSPoint(x: v.visibleRect.midX, y: headingRect.midY + v.textContainerOrigin.y)), "the heading is in view")
    tabs.select(0)
    main.follow("#Here")
    check(view().selectedRange().location == at("## Here"), "a heading in this note")
    tabs.close(1)
    check(tabs.current.editor === start, "closing goes back to where it was opened from")

    // Making notes
    let finder = tabs.finder!
    let made = try MainWindowController.makeNote("New/Idea v1.2", from: file("Start.md"), finder)
    check(made == file("New/Idea v1.2.md") && fm.fileExists(atPath: made.path), "makes a note by path")
    check(try MainWindowController.makeNote("Beside", from: file("Sub/Deep note.md"), finder) == file("Sub/Beside.md"), "makes a note beside this one")
    try fm.createSymbolicLink(at: file("Out"), withDestinationURL: scratch)
    for bad in ["../Escape", "Out/Escape", "/etc/Escape", ".hidden", "Sub/../../Escape", ""] {
        check((try? MainWindowController.makeNote(bad, from: file("Start.md"), finder)) == nil, "refuses \(bad)")
    }
    check(!fm.fileExists(atPath: scratch.appendingPathComponent("Escape.md").path), "nothing made outside")

    // A link comes to life when its note appears.
    try Data("x".utf8).write(to: file("Sub/Nowhere.md"))
    wait(4) { attribute(.underlineStyle, "Nowhere") == nil }
    check(attribute(.underlineStyle, "Nowhere") == nil, "a new note is noticed")

    // Suggestions
    let editor = start.textView
    window.makeFirstResponder(editor)
    func type(_ s: String) { editor.insertText(s, replacementRange: editor.selectedRange()) }
    editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
    type("\nsee [[dee")
    editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    check(editor.string.hasSuffix("see [[Deep note]]"), "Return takes the suggestion: \(editor.string.suffix(20))")
    check(editor.selectedRange().location == editor.string.utf16.count, "caret after the link")
    type(" [[twi")
    editor.doCommand(by: #selector(NSResponder.moveDown(_:)))
    editor.doCommand(by: #selector(NSResponder.insertTab(_:)))
    check(editor.string.hasSuffix("[[Sub/Twin]]") || editor.string.hasSuffix("[[Twin]]"), "same names get their folders: \(editor.string.suffix(20))")
    type(" [[zzz")
    editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    check(editor.string.hasSuffix("[[zzz\n"), "no suggestion, so Return is Return")
    check(start.save(), "saves")
}
