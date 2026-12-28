import AppKit

/// Where Markdown is typed: a note, or one cell of a table in it.
class MarkdownTextView: PrivateTextView {
    func replace(_ range: NSRange, with text: String) {
        guard shouldChangeText(in: range, replacementString: text) else { return }
        textStorage?.replaceCharacters(in: range, with: text)
        didChangeText()
    }

    /// Supplied by the editor: what the whole document says this line is.
    var typingLineKind: ((Int) -> LineKind)?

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
