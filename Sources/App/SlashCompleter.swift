import AppKit

/// Opens the / menu while "/" and a few letters are being typed, and puts in what is chosen.
final class SlashCompleter {
    private(set) var matches: [SlashItem] = []
    var isOpen: Bool { list.isOpen }

    private unowned let textView: EditorTextView
    private let list: SuggestionList
    /// Puts in a template, in place of what was typed.
    var onTemplate: (String, NSRange) -> Void = { _, _ in }
    var templates: () -> [String] = { [] }
    var databases: () -> [String] = { [] }
    /// Puts in a database: one there is, or a new one written in the note.
    var onDatabase: (String?) -> Void = { _ in }
    var onFootnote: () -> Void = {}
    /// Only templates are listed, until the menu closes.
    var onlyTemplates = false
    private var isAccepting = false
    /// Where the "/" is that Escape was pressed on. It is only text from then on.
    private var dismissed: Int?

    init(_ textView: EditorTextView) {
        self.textView = textView
        list = SuggestionList(textView, label: "Things to insert")
        list.onChoose = { [weak self] in self?.accept($0) }
        list.onDismiss = { [weak self] in self?.dismissed = self?.typed?.range.location }
    }

    /// The "/" and what follows it, up to the caret.
    private var typed: (range: NSRange, text: String)? {
        let caret = textView.selectedRange(), ns = textView.string as NSString
        guard caret.length == 0, ![.code, .fence, .frontMatter, .tableRow, .tableDelimiter].contains(textView.typingLineKind?(caret.location) ?? .paragraph) else { return nil }
        let line = ns.lineRange(for: NSRange(location: caret.location, length: 0))
        guard let query = SlashMenu.query(in: ns.substring(with: NSRange(location: line.location, length: caret.location - line.location))) else { return nil }
        let start = line.location + query.start
        return (NSRange(location: start, length: caret.location - start), query.text)
    }

    func textChanged() {
        guard !isAccepting, textView.window?.firstResponder === textView, !textView.hasMarkedText(), let typed else {
            dismissed = nil
            onlyTemplates = false
            return close()
        }
        guard typed.range.location != dismissed else { return }
        dismissed = nil
        let mine = SlashMenu.templates(templates())
        matches = SlashMenu.matches(typed.text, in: onlyTemplates ? mine : SlashMenu.items() + mine + SlashMenu.databases(databases()))
        list.show(matches.map { .init(title: $0.name, symbol: $0.symbol, hint: $0.hint) }, at: typed.range)
    }

    func caretMoved() {
        if typed == nil {
            onlyTemplates = false
            if isOpen { close() }
        }
    }

    func scrolled() {
        if isOpen, let typed { list.place(at: typed.range) }
    }

    func close() { list.close() }
    func handle(_ command: Selector) -> Bool { list.handle(command) }

    private func accept(_ row: Int) {
        guard matches.indices.contains(row), let typed else { return }
        let kind = matches[row].kind, ns = textView.string as NSString
        onlyTemplates = false
        if case .template(let path) = kind {
            isAccepting = true
            defer { isAccepting = false }
            return onTemplate(path, typed.range)
        }
        var end = 0, line = NSRange()
        ns.getLineStart(&line.location, end: nil, contentsEnd: &end, for: NSRange(location: typed.range.location, length: 0))
        line.length = end - line.location
        let new = SlashMenu.applied(kind, to: ns.substring(with: line), from: typed.range.location - line.location, to: NSMaxRange(typed.range) - line.location)
        isAccepting = true
        textView.breakUndoCoalescing()
        textView.replace(line, with: new.line)
        textView.setSelectedRange(NSRange(location: line.location + new.caret, length: 0))
        isAccepting = false
        switch kind {
        case .table(let columns, let rows): textView.tables?.insert(MarkdownTable(columns: columns, rows: rows))
        case .file: NSApp.sendAction(#selector(MainWindowController.embedFile(_:)), to: nil, from: textView)
        case .newDatabase(let isBlock): if isBlock { onDatabase(nil) } else { NSApp.sendAction(#selector(MainWindowController.embedNewDatabase(_:)), to: nil, from: textView) }
        case .database(let path): onDatabase(path)
        case .footnote: onFootnote()
        case .property: textView.properties?.addProperty()
        default: textView.scrollRangeToVisible(textView.selectedRange())
        }
    }
}

extension EditorTextView {
    /// Types the "/" that opens the menu, after a space if there is a word before it.
    @objc func openSlashMenu(_ sender: Any?) {
        let place = selectedRange(), before = place.location > 0 ? (string as NSString).substring(with: NSRange(location: place.location - 1, length: 1)) : " "
        insertText(before.allSatisfy(\.isWhitespace) ? "/" : " /", replacementRange: place)
    }
}
