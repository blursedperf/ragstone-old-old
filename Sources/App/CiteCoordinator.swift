import AppKit

/// Checks a note's footnotes as it is written, underlines what is not as the AGLC has it, and explains it in a box.
final class CiteCoordinator {
    static let changed = Notification.Name("CitationsChanged")
    unowned let textView: EditorTextView
    var properties: () -> PropertyBlock? = { nil }
    /// What was found when the text was last looked through. Nil in a note that is not checked.
    private(set) var note: CiteNote?
    /// The same, but nil if the text has changed since.
    var latest: CiteNote? { isLatest ? note : nil }
    private var isLatest = false
    /// A footnote is to be written, whose text is at that place.
    var onWrite: (Int) -> Void = { _ in }
    private(set) var isOn = false
    private var version = 0, footnote: Int?, wait: Timer?
    private(set) lazy var box = CiteBox(self)

    init(_ textView: EditorTextView) {
        self.textView = textView
        textView.cites = self
        NotificationCenter.default.addObserver(self, selector: #selector(look), name: CiteSettings.changed, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(mark), name: ThemeStore.changed, object: nil)
    }

    // MARK: Following the note

    func reset() {
        box.close()
        (note, isLatest) = (nil, false)
        look()
    }

    func textChanged() {
        version += 1
        isLatest = false
        box.close()
        wait?.invalidate()
        wait = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: false) { [weak self] _ in self?.look() }
    }

    /// A footnote that is being typed is not told that it is unfinished until the caret leaves it.
    func selectionChanged() {
        guard let note, wait?.isValid != true, place(in: note) != footnote else { return }
        look()
    }

    private func place(in note: CiteNote) -> Int? {
        let caret = textView.selectedRange().location
        return note.footnotes.all.firstIndex { $0.holds(caret, caret) }
    }

    @objc private func look() {
        wait?.invalidate()
        version += 1
        let settings = CiteSettings.current
        isOn = settings.covers(properties())
        guard isOn else {
            note = nil
            return shown()
        }
        let now = version, text = textView.string, options = CiteNote.Options(off: settings.off, showsInfo: settings.showsInfo, caret: textView.selectedRange().location)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let note = CiteNote(text, options)
            DispatchQueue.main.async {
                guard let self, self.version == now else { return }
                (self.note, self.isLatest) = (note, true)
                self.footnote = self.place(in: note)
                self.shown()
            }
        }
    }

    private func shown() {
        mark()
        // Later, because the note may be closing along with its pane, and the window is not to be asked about it halfway.
        DispatchQueue.main.async { [weak textView] in textView.map { NotificationCenter.default.post(name: Self.changed, object: $0) } }
    }

    // MARK: Underlines

    static func color(_ severity: CiteIssue.Severity) -> NSColor { severity == .error ? .systemRed : severity == .warning ? .systemOrange : .systemGray }

    @objc private func mark() {
        guard let layout = textView.layoutManager else { return }
        let length = textView.string.utf16.count, all = NSRange(location: 0, length: length)
        for key in [NSAttributedString.Key.underlineStyle, .underlineColor] { layout.removeTemporaryAttribute(key, forCharacterRange: all) }
        guard let note, CiteSettings.current.underlines else { return }
        // The worst goes on last, so that it is the one seen.
        for issue in note.issues.sorted(by: { $0.severity.rank < $1.severity.rank }) where issue.range.upperBound <= length {
            let style: NSUnderlineStyle = issue.severity == .info ? [.thick, .patternDot] : .thick
            layout.addTemporaryAttributes([.underlineStyle: style.rawValue, .underlineColor: Self.color(issue.severity)], forCharacterRange: NSRange(issue.range))
        }
    }

    // MARK: The box

    /// What there is to say about a place in the text.
    func about(_ place: Int) -> (footnote: Footnotes.Footnote?, issues: [CiteIssue]) {
        guard let note else { return (nil, []) }
        let number = note.footnotes.references.first { $0.range.contains(place) }.flatMap { found in note.footnotes.all.first { $0.label == found.label && $0.definition != nil } }
        return (number, CiteSettings.current.underlines ? note.issues.filter { $0.range.contains(place) } : [])
    }

    func rest(at point: NSPoint) {
        guard let place = textView.character(at: point) else { return box.leave() }
        box.rest(on: place)
    }

    /// Goes to an issue, and opens the box at it.
    func show(_ issue: CiteIssue) {
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: issue.range.lowerBound, length: 0))
        textView.scrollRangeToVisible(NSRange(issue.range))
        box.open(at: issue.range.lowerBound)
    }

    func edit(_ footnote: Footnotes.Footnote) {
        guard let definition = footnote.definition else { return }
        box.close()
        onWrite(definition.range.upperBound)
    }

    // MARK: Putting things right

    func fix(_ issue: CiteIssue) {
        guard let fix = issue.fix, note != nil else { return }
        box.close()
        textView.breakUndoCoalescing()
        textView.replace(NSRange(fix.range), with: fix.text)
        look()
    }

    func ignore(_ rule: String) {
        box.close()
        CiteSettings.current.off.insert(rule)
    }

    /// Returns how many were put right.
    func fixAll() -> Int {
        let old = textView.string, (new, count) = CiteNote.fixingAll(old, without: CiteSettings.current.off)
        guard let edit = TextEdit.between(Array(old.utf16), Array(new.utf16)) else { return 0 }
        box.close()
        let caret = textView.selectedRange().location
        textView.breakUndoCoalescing()
        textView.replace(edit.range, with: edit.text)
        textView.setSelectedRange(NSRange(location: caret <= edit.range.location ? caret : min(caret, textView.string.utf16.count), length: 0))
        look()
        return count
    }
}

extension CiteIssue.Severity {
    var rank: Int { self == .error ? 2 : self == .warning ? 1 : 0 }
    var title: String { self == .error ? "Error" : self == .warning ? "Warning" : "Suggestion" }
}

extension CiteIssue {
    /// What its button says it will do.
    func fixTitle(in text: String) -> String {
        guard let fix else { return "" }
        if let label = fix.label { return label }
        let quote = { (s: String) in "“\(s.count > 40 ? s.prefix(40) + "…" : s)”" }, old = text.cut(fix.range).trimmed
        if fix.text.isEmpty { return old.isEmpty ? "Remove the Space" : "Remove \(quote(old))" }
        return fix.range.isEmpty ? "Add \(quote(fix.text))" : "Change to \(quote(fix.text.trimmed))"
    }
}
