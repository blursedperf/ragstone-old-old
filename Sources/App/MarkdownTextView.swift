import AppKit

/// Where Markdown is typed: a note, or one cell of a table in it.
class MarkdownTextView: PrivateTextView {
    func replace(_ range: NSRange, with text: String) {
        guard shouldChangeText(in: range, replacementString: text) else { return }
        textStorage?.replaceCharacters(in: range, with: text)
        didChangeText()
    }

    func character(at point: NSPoint) -> Int? {
        guard let layoutManager, let textContainer, let storage = textStorage, storage.length > 0 else { return nil }
        let p = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layoutManager.glyphIndex(for: p, in: textContainer)
        guard layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer)
            .insetBy(dx: -2, dy: -2).contains(p) else { return nil }
        let c = layoutManager.characterIndexForGlyph(at: glyph)
        return c < storage.length ? c : nil
    }

    /// Supplied by the editor: what the whole document says this line is.
    var typingLineKind: ((Int) -> LineKind)?

    // MARK: One step at a time

    // The system goes over hidden marks as if they were not there. Stopping before them is what shows them.
    override func moveRight(_ sender: Any?) { if !step(forward: true) { super.moveRight(sender) } }
    override func moveLeft(_ sender: Any?) { if !step(forward: false) { super.moveLeft(sender) } }

    private func step(forward: Bool) -> Bool {
        let place = selectedRange(), text = string as NSString
        guard place.length == 0, !hasMarkedText(), forward ? place.location < text.length : place.location > 0 else { return false }
        let crossed = text.rangeOfComposedCharacterSequence(at: forward ? place.location : place.location - 1)
        let to = forward ? NSMaxRange(crossed) : crossed.location, next = forward ? to : to - 1
        guard next >= 0, next < text.length, let marks = textStorage?.attributes(at: next, effectiveRange: nil), marks[.mdHidden] != nil || marks[.mdCollapsed] != nil else { return false }
        setSelectedRange(NSRange(location: to, length: 0))
        scrollRangeToVisible(selectedRange())
        return true
    }

    // MARK: Bold and italic

    @objc func toggleBold(_ sender: Any?) { wrap("**") }
    @objc func toggleItalic(_ sender: Any?) { wrap("*") }

    private func wrap(_ mark: String) {
        let r = selectedRange()
        let n = mark.utf16.count
        let ns = string as NSString
        let outer = NSRange(location: r.location - n, length: r.length + 2 * n)
        let inner = ns.substring(with: r)
        if outer.location >= 0, NSMaxRange(outer) <= ns.length, ns.substring(with: outer) == mark + inner + mark,
           // "*" next to another "*" belongs to bold, not italic.
           n == 2 || outer.location == 0 || ns.substring(with: NSRange(location: outer.location - 1, length: 1)) != "*" {
            replace(outer, with: inner)
            setSelectedRange(NSRange(location: outer.location, length: r.length))
        } else {
            replace(r, with: mark + inner + mark)
            setSelectedRange(NSRange(location: r.location + n, length: r.length))
        }
    }
}
