import AppKit

/// Changes that did not come from typing here, and the same note in another pane.
extension EditorController {
    /// Where a place in the text goes when some of it is replaced: beside the same text, or if that is gone, to the end
    /// of what took its place.
    private static func moved(_ place: NSRange, _ range: NSRange, _ length: Int, _ old: String = "", _ now: String = "") -> NSRange {
        // In a footnote that is put somewhere else, it goes too.
        if place.length == 0, place.location > range.location, place.location <= NSMaxRange(range), old.contains("\n"), let line = FootnoteOrder.place(place.location - range.location, in: old, after: now) { return NSRange(location: range.location + line, length: 0) }
        func new(_ n: Int) -> Int { n <= range.location ? n : n >= NSMaxRange(range) ? n + length - range.length : range.location + length }
        let start = new(place.location)
        return NSRange(location: start, length: new(NSMaxRange(place)) - start)
    }

    /// Makes many changes as one, in steps that each follow on from the one before. The note is only styled and saved
    /// at the end, in every pane, and the caret stays beside the same text.
    func change(_ steps: [[TextEdit]]) {
        guard let document, steps.contains(where: { !$0.isEmpty }) else { return }
        let editors = document.editors
        textView.breakUndoCoalescing()
        document.isChanging = true
        for editor in editors { editor.held = editor.textView.selectedRange() }
        for edit in steps.flatMap({ $0.reversed() }) {
            let old = (textView.string as NSString).substring(with: edit.range)
            for editor in editors { editor.held = editor.held.map { Self.moved($0, edit.range, edit.text.utf16.count, old, edit.text) } }
            textView.replace(edit.range, with: edit.text)
        }
        document.isChanging = false
        for editor in editors {
            editor.renderer.textChanged()
            if let held = editor.held { editor.textView.setSelectedRange(held) }
            editor.held = nil
            editor.closeLists()
            editor.keeper.changed(byTyping: false, isUndo: false)
        }
        document.changed(in: self)
        textView.breakUndoCoalescing()
    }

    /// Makes a change that was made in another pane. Its undo is kept there.
    func mirror(_ range: NSRange, _ text: String, isUndo: Bool) {
        isFilling = true
        defer { isFilling = false }
        textView.breakUndoCoalescing()
        let length = text.utf16.count
        if document?.isChanging == true {
            textView.textStorage?.replaceCharacters(in: range, with: text)
            return
        }
        let place = Self.moved(textView.selectedRange(), range, length)
        textView.textStorage?.replaceCharacters(in: range, with: text)
        let hasKeyboard = textView.window?.firstResponder === textView
        textView.setSelectedRange(isUndo && hasKeyboard ? NSRange(location: range.location + length, length: 0) : place)
        renderer.textChanged()
        keeper.changed(byTyping: false, isUndo: isUndo)
        closeLists()
        if isUndo, hasKeyboard { textView.scrollRangeToVisible(textView.selectedRange()) }
    }

    /// The caret and how far down the note is scrolled, to show it the same way in a new pane.
    var place: (selection: NSRange, top: NSPoint) {
        get { (textView.selectedRange(), textView.enclosingScrollView?.contentView.bounds.origin ?? .zero) }
        set {
            textView.setSelectedRange(newValue.selection)
            textView.layoutManager?.ensureLayout(for: textView.textContainer!)
            textView.scroll(newValue.top)
        }
    }
}
