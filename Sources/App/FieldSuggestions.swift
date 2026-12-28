import AppKit

/// Offers values under a field while it is typed in. A field shares its editor with others, so the list is made for the
/// editor each time the field gets the keyboard.
final class FieldSuggestions {
    /// Each value, and how it reads.
    private let options: [(value: String, shown: String)]
    private let choose: (String) -> Void
    private(set) var list: SuggestionList?
    private var offered: [String] = []
    /// Waits for typing or ↓, as one was just chosen.
    var isQuiet = false

    init(_ options: [(value: String, shown: String)], _ choose: @escaping (String) -> Void) { (self.options, self.choose) = (options, choose) }

    func begin(_ editor: NSTextView) {
        guard list == nil, !options.isEmpty else { return }
        let list = SuggestionList(editor, label: "Values in your notes")
        list.onChoose = { [weak self] n in
            guard let self, self.offered.indices.contains(n) else { return }
            self.choose(self.offered[n])
        }
        self.list = list
        // All of them, whatever is there already.
        if !isQuiet { show("", in: editor) }
    }

    func typed(_ text: String, in editor: NSTextView) { show(text, in: editor) }

    private func show(_ typed: String, in editor: NSTextView) {
        let typed = typed.trimmingCharacters(in: .whitespaces)
        let names = options.map(\.shown), fit = typed.isEmpty ? names : NoteLink.matches(typed, in: names, limit: 30)
        let found = fit.prefix(30).compactMap { name in options.first { $0.shown == name } }
        offered = found.map(\.value)
        // None is chosen until an arrow goes to one, so that Return keeps what was typed.
        list?.show(found.map { .init(title: $0.shown) }, at: NSRange(location: 0, length: editor.string.utf16.count), choosing: nil)
    }

    /// Takes the arrows, and Return, Tab and Escape once one is chosen.
    func handle(_ command: Selector, in editor: NSTextView) -> Bool {
        guard let list else { return false }
        if !list.isOpen {
            guard command == #selector(NSResponder.moveDown(_:)) else { return false }
            show("", in: editor)
            return list.isOpen
        }
        // Escape is for the field, unless an arrow has gone into the list.
        if command == #selector(NSResponder.cancelOperation(_:)), list.selected < 0 { list.close() }
        return list.handle(command)
    }

    func end() {
        list?.close()
        list = nil
    }
}
