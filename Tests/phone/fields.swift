import UIKit

/// A note's properties, as a box on its page.
@MainActor func testProperties(_ home: Home) async {
    let start = """
    ---
    # kept as it is
    court: High Court
    tags: [torts, duty]
    decided: 1932-05-26
    read: false
    pages: 42
    about: "[[Donoghue]]"
    ---
    # Heading

    Body text.

    """
    try? start.write(to: file("Torts/Props.md"), atomically: true, encoding: .utf8)
    try? "---\nodd: 1\nnot a property\n---\nText\n".write(to: file("Torts/Odd.md"), atomically: true, encoding: .utf8)
    home.lookAgain()
    await until("indexed") { home.indexer?.index.notes["Torts/Props.md"] != nil && home.indexer?.index.notes["Torts/Odd.md"] != nil }
    home.show(file("Torts/Props.md"))
    await until("loaded") { home.notePage?.isLoaded == true }
    guard let note = home.notePage else { return }
    let view = note.text, properties = note.properties, box = properties.box
    func value(_ n: Int) -> String { box.rows[n].value.accessibilityValue ?? "" }
    func heading() -> CGRect { view.layoutManager.boundingRect(forGlyphRange: view.layoutManager.glyphRange(forCharacterRange: (view.text as NSString).range(of: "Heading"), actualCharacterRange: nil), in: view.textContainer).offsetBy(dx: 0, dy: view.textContainerInset.top) }
    await pause()
    check(box.isFolded && box.rows.isEmpty && box.frame.height < 50 && heading().minY < 120, "folded when the note opens: \(box.frame) \(heading())")
    await shoot("49-folded")
    box.unfold()
    await pause()
    check(!box.isHidden && box.rows.map { $0.value.accessibilityLabel } == ["court", "tags", "decided", "read", "pages", "about"], "a row for each")
    check(value(0) == "High Court" && value(1) == "torts, duty" && value(3) == "Off" && value(4) == "42" && value(5) == "Donoghue" && !value(2).contains("1932-05"), "as people read them: \((0..<6).map(value))")
    check(isHidden(note, "court: High") && heading().minY >= box.frame.maxY && heading().minY < box.frame.maxY + 40, "over the lines, and the text starts under it: \(box.frame) \(heading())")
    check(box.frame.width > view.bounds.width - 50 && box.rows.allSatisfy { $0.parts.allSatisfy { $0.frame.maxX <= box.bounds.width } }, "fits the page")
    await shoot("50-properties")

    // Nothing else may change, such as --- into a longer dash
    let quotes = "A \"quote\" -- and it's --- so...\n"
    view.replace(NSRange(location: view.text.utf16.count, length: 0), with: quotes)
    view.replace((view.text as NSString).range(of: "Body"), with: "New")
    check(view.text == start.replacingOccurrences(of: "Body", with: "New") + quotes, "exactly what was asked: \(view.text!)")
    view.undoManager?.undo()
    check(view.text == start || view.text == start + quotes, "undone")
    if view.text != start { view.undoManager?.undo() }
    check(view.text == start, "all of it")

    // Changing them
    box.onValue(3)
    await until("checked off, and saved") { onDisk("Torts/Props.md").contains("read: true") || { note.save(); return false }() }
    check(!view.isFirstResponder && value(3) == "On", "with no keyboard")
    func sheet() -> PropertySheet? { (home.presentedViewController as? UINavigationController)?.viewControllers.first as? PropertySheet }
    func finish(_ typed: String?) async {
        await until("sheet") { sheet()?.view.window != nil }
        await pause(0.6)
        if let typed, let field = sheet()?.view.firstField() { field.text = typed; field.sendActions(for: .editingChanged) }
    }
    box.onValue(0)
    await finish("Privy Council")
    await shoot("51-value")
    sheet()?.done()
    await until("closed") { home.presentedViewController == nil }
    check(view.text.contains("court: Privy Council\n") && view.text.contains("# kept as it is"), "a value, with the rest left alone")
    box.onValue(1)
    await finish("negligence")
    await shoot("52-list")
    sheet()?.done()
    await until("closed") { home.presentedViewController == nil }
    check(view.text.contains("tags: [torts, duty, negligence]"), "an item")
    box.onValue(2)
    await finish(nil)
    await shoot("53-date")
    sheet()?.done()
    await until("closed") { home.presentedViewController == nil }
    check(view.text.contains("decided: 1932-05-26"), "a day stays as it was in any time zone")
    box.onValue(4)
    await finish("lots")
    check(sheet()?.done() == false, "a number has to be one")
    home.dismiss(animated: false)
    await until("closed") { home.presentedViewController == nil }
    check(view.text.contains("pages: 42"), "and is left as it was")

    note.addProperty()
    await finish("done")
    sheet()?.done()
    await until("added") { view.text.contains("done: false\n---") }
    note.rename("done", to: "finished")
    check(view.text.contains("finished: false"), "renamed")
    note.setKind(.text, properties.block!.entry("pages")!.property)
    check(properties.kinds.kind(of: properties.block!.entry("pages")!.property) == .text || view.text.contains("pages: \"42\""), "another kind: \(view.text!.prefix(200))")

    // Typing and changes made for it, undone in turn
    view.becomeFirstResponder()
    await pause()
    let was = view.text!
    view.selectedRange = NSRange(location: was.utf16.count, length: 0)
    for letter in ["o", "n", "e"] { view.insertText(letter); await pause(0.05) }
    view.selectedRange = NSRange(location: was.utf16.count, length: 3)
    view.wrap("**")
    await pause(0.05)
    view.selectedRange = NSRange(location: view.text.utf16.count, length: 0)
    for letter in ["t", "w", "o"] { view.insertText(letter); await pause(0.05) }
    check(view.text == was + "**one**two", "typed")
    let typed = view.text!
    var steps = 0
    while view.text != was, steps < 12 { view.undoManager?.undo(); steps += 1; await pause(0.05) }
    check(view.text == was, "back to where it was, in \(steps) steps: \(view.text.suffix(20))")
    for _ in 0..<steps { view.undoManager?.redo(); await pause(0.05) }
    check(view.text == typed, "and again: \(view.text.suffix(20))")
    for _ in 0..<steps { view.undoManager?.undo(); await pause(0.05) }

    // The caret stays out of the lines
    view.selectedRange = NSRange(location: 6, length: 0)
    let body = (view.text as NSString).range(of: "# Heading").location
    check(view.selectedRange.location == body, "the caret goes under the box: \(view.selectedRange) \(body)")
    check(!note.textView(view, shouldChangeTextIn: NSRange(location: body - 1, length: 1), replacementText: ""), "Delete does not join the text to it")
    properties.showAsText()
    await pause()
    check(box.isHidden && !isHidden(note, "court: Privy"), "as text")
    await shoot("54-as-text")
    view.selectedRange = NSRange(location: view.text.utf16.count, length: 0)
    await pause()
    check(!box.isHidden, "and back once the caret has left")
    view.resignFirstResponder()

    box.rows.isEmpty ? () : box.subviews.compactMap { $0 as? BoxButton }.first { $0.accessibilityValue == "Open" }?.sendActions(for: .touchUpInside)
    await pause()
    check(box.isFolded && box.frame.height < 50 && heading().minY < 120, "folds: \(box.frame) \(heading())")
    box.subviews.compactMap { $0 as? BoxButton }.first { $0.accessibilityValue == "Closed" }?.sendActions(for: .touchUpInside)
    for name in properties.block!.entries.map(\.property.name) { properties.write(properties.block!.removing(name)) }
    check(view.text.contains("# kept as it is"), "a comment stays")

    home.show(file("Torts/Odd.md"))
    await until("loaded") { home.notePage?.isLoaded == true }
    if let odd = home.notePage { check(odd.properties.box.isHidden && !isHidden(odd, "odd: 1"), "lines that are not understood show as they are") }
    home.show(file("Cases/Donoghue.md"))
    await until("loaded") { home.notePage?.isLoaded == true }
    home.notePage?.add("done")
    check(home.notePage?.text.text.hasPrefix("---\ndone: false\n---\n") == true && home.notePage?.properties.box.isFolded == false, "a note's first, in an open box")
    home.notePage?.properties.write(PropertyBlock([]))
    check(home.notePage?.text.text.hasPrefix("---") == false, "and its last takes the lines too")
    ThemeStore.shared.mode = .dark
    home.show(file("Torts/Duty.md"))
    await shoot("55-dark-properties")
    ThemeStore.shared.mode = .system
}

private extension UIView {
    @MainActor func firstField() -> UITextField? { self as? UITextField ?? subviews.lazy.compactMap { $0.firstField() }.first }
}
