import AppKit

/// Suggests notes and files while a [[link]] is being typed.
final class LinkCompleter {
    /// Everything that can be linked to.
    var names: () -> [String] = { [] }
    private(set) var matches: [String] = []
    var isOpen: Bool { list.isOpen }

    private unowned let textView: MarkdownTextView
    private let list: SuggestionList
    private var isAccepting = false

    init(_ textView: MarkdownTextView) {
        self.textView = textView
        list = SuggestionList(textView, label: "Link suggestions")
        list.onChoose = { [weak self] in self?.accept($0) }
    }

    /// The text between "[[" and the caret.
    private var typedRange: NSRange? {
        let caret = textView.selectedRange()
        guard caret.length == 0, textView.typingLineKind?(caret.location) != .code else { return nil }
        let ns = textView.string as NSString
        let line = ns.lineRange(for: NSRange(location: caret.location, length: 0))
        let before = Array(ns.substring(with: NSRange(location: line.location, length: caret.location - line.location)).utf16.suffix(200))
        guard let open = NoteLink.openLink(in: before) else { return nil }
        return NSRange(location: caret.location - (before.count - open), length: before.count - open)
    }

    func typed() {
        guard !isAccepting, textView.window != nil, !textView.hasMarkedText(), let range = typedRange else { return close() }
        matches = NoteLink.matches((textView.string as NSString).substring(with: range), in: names())
        list.show(matches.map { .init(title: $0) }, at: range)
    }

    /// The list only opens on typing. Moving out of the link closes it.
    func caretMoved() {
        if isOpen, typedRange == nil { close() }
    }

    /// Keeps the list beside the text. Typing on the last line scrolls the note too.
    func scrolled() {
        if isOpen, let range = typedRange { list.place(at: range) }
    }

    func close() { list.close() }
    func handle(_ command: Selector) -> Bool { list.handle(command) }

    private func accept(_ row: Int) {
        guard matches.indices.contains(row), let range = typedRange else { return }
        let name = matches[row]
        isAccepting = true
        defer { isAccepting = false }
        let ns = textView.string as NSString
        let isClosed = ns.substring(from: NSMaxRange(range)).hasPrefix("]]")
        textView.replace(range, with: isClosed ? name : name + "]]")
        textView.setSelectedRange(NSRange(location: range.location + name.utf16.count + 2, length: 0))
    }
}
