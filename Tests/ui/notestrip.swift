import AppKit

/// Footnotes: added, written in the strip, moved about and put in order.
func testFootnotes() throws {
    let start = """
    ---
    aglc: true
    ---
    The Court rejected *terra nullius*. The Act followed.[^1] It was applied again.[^2]

    | Case | Held |
    |------|------|
    | Mabo | Yes  |

    [^1]: *Mabo v Queensland [No 2]* (1992) 175 CLR 1.
    [^2]: *Mabo* (n 1) 42.

    """
    let essay = notes.appendingPathComponent("Essay.md"), plain = notes.appendingPathComponent("Plain.md")
    try Data(start.utf8).write(to: essay)
    try Data("Text.[^b] More.[^a]\n\n[^b]: One.\n\nMiddle.\n\n[^a]: Two.\n".utf8).write(to: plain)
    main.use(notes)
    _ = main.open(essay)
    let editor = main.editor, view = editor.textView
    let enter = #selector(NSResponder.insertNewline(_:)), escape = #selector(NSResponder.cancelOperation(_:))
    func text() -> String { view.string }
    func settle() { wait(5) { editor.cites.latest != nil }; spin(0.7) }
    func caret(after words: String, in v: NSTextView? = nil) {
        let v = v ?? view
        window.makeFirstResponder(v)
        v.setSelectedRange(NSRange(location: (v.string as NSString).range(of: words).upperBound, length: 0))
    }
    func type(_ words: String, in v: NSTextView) { for c in words { v.insertText(String(c), replacementRange: v.selectedRange()) } }
    settle()

    // Added in the middle
    caret(after: "nullius*")
    main.addFootnote(nil)
    spin(0.2)
    let strip = editor.strip, below = strip.editor.textView
    check(text().contains("nullius*.[^1] The Act followed.[^2] It was applied again.[^3]") && text().contains("[^1]: \n[^2]: *Mabo v") && text().contains("[^3]: *Mabo* (n 2) 42."), "the rest moves up: \(text())")
    check(text().contains("| Mabo | Yes  |\n\n[^1]"), "the table is left alone")
    check(strip.isOpen && window.firstResponder === below && below.string == text(), "written in the strip")
    check((below.string as NSString).substring(to: below.selectedRange().location).hasSuffix("[^1]: "), "in its place")
    check((text() as NSString).substring(to: view.selectedRange().location).hasSuffix("nullius*.[^1]"), "the note's caret is after the number")
    type("Ibid 5", in: below)
    check(!strip.editor.textView(below, doCommandBy: enter), "Return is a line break until it is finished")
    type(".", in: below)
    spin(0.1)
    snap("210-strip")
    check(text().contains("[^1]: Ibid 5.\n"), "in the note as it is typed")
    check(strip.editor.textView(below, doCommandBy: enter), "finished")
    check(!strip.isOpen && window.firstResponder === view && (text() as NSString).substring(to: view.selectedRange().location).hasSuffix("[^1]"), "back to the sentence")
    settle()

    // Undone
    let made = text()
    var steps = 0
    while text() != start, steps < 12 { editor.document!.undo.undo(); spin(0.05); steps += 1 }
    check(text() == start, "all undone in \(steps): \(text())")
    settle()
    check(text() == start, "and not done over again")
    while editor.document!.undo.canRedo { editor.document!.undo.redo(); spin(0.05) }
    check(text() == made, "and redone: \(text())")
    settle()

    // A number that is moved takes its footnote with it
    let last = (text() as NSString).range(of: "[^3]")
    window.makeFirstResponder(view)
    view.insertText("", replacementRange: last)
    settle()
    check(!text().contains("again.[^2]") && text().contains("[^3]: *Mabo* (n 2)"), "nothing yet, with one cut")
    view.insertText("[^3]", replacementRange: NSRange(location: (text() as NSString).range(of: "The Court").location, length: 0))
    // With the caret in a footnote that is about to move
    let caretWords = (text() as NSString).range(of: "CLR 1.").upperBound
    view.setSelectedRange(NSRange(location: caretWords, length: 0))
    settle()
    check(text().contains("[^1]The Court rejected *terra nullius*.[^2] The Act followed.[^3] It"), "numbered again: \(text())")
    check(text().contains("[^1]: *Mabo* (n 3) 42.\n[^2]: Ibid 5.\n[^3]: *Mabo v"), "in the new order, and (n 3) follows: \(text())")
    check(view.selectedRange().location == (text() as NSString).range(of: "CLR 1.").upperBound, "the caret goes with it: \(view.selectedRange())")
    check(editor.isDirty || (try? String(contentsOf: essay, encoding: .utf8)) == text(), "to be saved")

    // Going between them
    caret(after: "[^2]")
    main.jumpFootnote(nil)
    check(strip.isOpen && (below.string as NSString).substring(to: below.selectedRange().location).hasSuffix("Ibid 5."), "to its text")
    check(strip.editor.textView(below, doCommandBy: escape) && strip.isOpen && window.firstResponder === view, "Escape goes back, and leaves the strip")
    main.closeFootnotes(nil)
    check(!strip.isOpen, "closed")
    check(main.content.isShared == false, "the strip is not another pane")
    FootnoteSettings.current.usesStrip = false
    caret(after: "It was applied again.")
    main.addFootnote(nil)
    check(!strip.isOpen && window.firstResponder === view && (text() as NSString).substring(to: view.selectedRange().location).hasSuffix("[^4]: "), "in the note itself")
    check(editor.textView(view, doCommandBy: escape) && (text() as NSString).substring(to: view.selectedRange().location).hasSuffix("again.[^4]"), "and back")
    FootnoteSettings.current = FootnoteSettings()

    // From the / menu
    caret(after: "The Act followed.[^3]")
    type(" /footn", in: view)
    spin(0.1)
    check(editor.slash.matches.first?.kind == .footnote, "in the / menu")
    _ = editor.textView(view, doCommandBy: enter)
    spin(0.1)
    check(strip.isOpen && text().contains("followed.[^3][^4] It") && !text().contains("/footn"), "added from it: \(text())")
    strip.leave()

    // Tidied on leaving, but only where notes are checked
    _ = main.open(plain)
    spin(0.3)
    let other = main.editor
    _ = main.open(essay)
    spin(0.3)
    check(other.textView.string.contains("Middle.\n\n[^a]"), "left as it is")
    _ = main.open(plain)
    main.tidyFootnotes(nil)
    check(other.textView.string == "Text.[^1] More.[^2]\n\nMiddle.\n\n[^1]: One.\n[^2]: Two.\n", "unless it is asked for: \(other.textView.string)")
    other.document!.undo.undo()
    spin()
    main.toggleCitations(nil)
    wait(5) { other.cites.latest != nil }
    _ = main.open(essay)
    spin(0.3)
    check(other.textView.string.hasSuffix("Middle.\n\n[^1]: One.\n[^2]: Two.\n"), "tidied on leaving: \(other.textView.string)")

    // Closing the note with the strip open
    _ = main.open(essay)
    caret(after: "The Court")
    main.jumpFootnote(nil)
    check(strip.isOpen, "open")
    let written = text()
    main.closeTab(nil)
    spin(0.3)
    check((try? String(contentsOf: essay, encoding: .utf8)) == written, "saved as it closed")
    _ = main.open(essay)
    ThemeStore.shared.mode = .dark
    caret(after: "[^1]")
    main.jumpFootnote(nil)
    spin(0.3)
    snap("211-dark")
    let shown = main.editor.strip.editor.textView, glyph = shown.layoutManager!.glyphIndexForCharacter(at: shown.selectedRange().location - 1)
    check(shown.visibleRect.contains(shown.layoutManager!.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: shown.textContainer!).offsetBy(dx: shown.textContainerOrigin.x, dy: shown.textContainerOrigin.y)), "the footnote is in sight")

    // Many at once
    let long = "---\naglc: true\n---\n" + (1...300).map { "Claim \($0).[^\($0)]\n\n" }.joined() + (1...300).map { "[^\($0)]: *Case* (n \(max(1, $0 - 1))) 5.\n" }.joined()
    let big = notes.appendingPathComponent("Big.md")
    try Data(long.utf8).write(to: big)
    _ = main.open(big)
    let v = main.editor.textView
    v.setSelectedRange(NSRange(location: (v.string as NSString).range(of: "Claim 1.").upperBound - 1, length: 0))
    let clock = ContinuousClock.now
    main.addFootnote(nil)
    let took = ContinuousClock.now - clock
    print("footnote added before 300 others in \(took)")
    check(v.string.contains("Claim 300.[^301]") && v.string.contains("[^301]: *Case* (n 300)") && took < .seconds(2), "all moved up")
}
