import AppKit

/// Adding footnotes, and going between them and the text.
extension EditorController {
    /// The note itself, for the strip of footnotes below it.
    var whole: EditorController { home ?? self }

    // MARK: Adding

    /// Adds a footnote at the caret, and goes to where it is written.
    func addFootnote() {
        let note = whole, view = note.textView, holder = view.window?.firstResponder as? NSView
        guard note.note != nil, holder === view || holder?.isDescendant(of: view) != true else { return NSSound.beep() }
        note.keeper.finish()
        let settings = FootnoteSettings.current
        guard let new = FootnoteTidy.add(view.string, at: NSMaxRange(view.selectedRange()), settings.tidying, follows: settings.follows) else {
            return Dialog.tell("A footnote can’t go here", "Footnotes go in the text, not in code, comments or other footnotes.", over: view.window)
        }
        note.change(new.steps)
        view.setSelectedRange(NSRange(location: new.reference, length: 0))
        note.write(at: new.text)
    }

    /// Goes to a footnote's text, in the strip or in the note.
    func write(at place: Int) {
        let note = whole
        guard FootnoteSettings.current.usesStrip else { return note.select(place) }
        do { try note.strip.open(at: place) } catch { note.select(place) }
    }

    func select(_ place: Int) {
        textView.window?.makeFirstResponder(textView)
        textView.layoutManager?.ensureLayout(forCharacterRange: NSRange(location: 0, length: min(place, textView.string.utf16.count)))
        textView.sizeToFit()
        textView.setSelectedRange(NSRange(location: min(place, textView.string.utf16.count), length: 0))
        textView.scrollRangeToVisible(textView.selectedRange())
    }

    // MARK: Going back

    /// Return after the last full stop of a footnote, and Escape in one.
    func finishFootnote(_ command: Selector) -> Bool {
        let isEscape = command == #selector(NSResponder.cancelOperation(_:)), caret = textView.selectedRange()
        guard isEscape || command == #selector(NSResponder.insertNewline(_:)), caret.length == 0, FootnoteSettings.current.goesBack, textView.string.contains("[^") else { return false }
        let found = Footnotes(textView.string)
        guard let place = found.place(at: caret.location), place.reference != nil, isEscape || found.isFinished(at: caret.location, in: textView.string) else { return false }
        return goBack(place, isDone: !isEscape || textView.string.cut(place.text).trimmed.isEmpty)
    }

    private func goBack(_ place: Footnotes.Place, isDone: Bool) -> Bool {
        guard let reference = place.reference else { return false }
        whole.select(reference)
        if home != nil, isDone, FootnoteSettings.current.closesStrip { whole.strip.leave() }
        return true
    }

    /// From a footnote to its number, or from the text to the footnote of the number at the caret or before it.
    func jumpFootnote() {
        let found = Footnotes(textView.string), caret = textView.selectedRange().location
        if let place = found.place(at: caret), goBack(place, isDone: false) { return }
        guard let definition = found.footnote(near: caret)?.definition else { return NSSound.beep() }
        write(at: definition.range.upperBound)
    }

    /// The strip shows the footnote whose number the caret is at.
    func showInStrip() {
        guard hasStrip, strip.isOpen, textView.window?.firstResponder === textView else { return }
        let caret = textView.selectedRange().location
        guard let text = cites.latest?.footnotes.all.first(where: { $0.references.contains { caret >= $0.range.lowerBound && caret <= $0.range.upperBound } })?.definition?.range else { return }
        strip.editor.textView.scrollRangeToVisible(NSRange(text))
    }

    // MARK: Tidying

    /// Returns whether anything was moved. Nil if it could not be done safely.
    func tidyFootnotes() -> Bool? {
        guard let (edits, _) = FootnoteTidy.tidy(textView.string, FootnoteSettings.current.tidying) else { return nil }
        guard !edits.isEmpty else { return false }
        // Each keeps its place in the order, so “(n 3)” is right as it is.
        change([edits])
        return true
    }

    /// Another tab was chosen, or this one is closing. A note with a footnote that is halfway is left alone.
    func tidyOnLeaving() {
        guard note != nil, home == nil, cites.isOn, FootnoteSettings.current.tidiesOnLeaving, textView.string.contains("[^"), !Footnotes(textView.string).all.contains(where: { $0.label != nil && $0.definition == nil }) else { return }
        keeper.finish()
        _ = tidyFootnotes()
    }
}
