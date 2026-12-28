import AppKit

/// Draws a note's properties as a box over the lines they are written on, and writes what is changed in it back to
/// those lines. The lines show as they are written while the caret is in them, and if they are not understood.
final class PropertiesCoordinator {
    unowned let textView: EditorTextView
    var finder: FileFinder?
    /// Styles these lines again, because the room they take has changed.
    var onHeights: ([Int]) -> Void = { _ in }
    private(set) var block: PropertyBlock?
    /// The lines and the --- round them, without the last line break.
    private(set) var range = NSRange(location: 0, length: 0)
    private(set) var isRaw = false
    let view: PropertiesView
    private var count = 0, heights: [Int: CGFloat] = [:]
    private var isWriting = false, isScheduled = false

    var isDrawn: Bool { block?.isPlain == true && !isRaw }
    var undo: UndoManager? { textView.undoManager }
    private var isUndoing: Bool { undo?.isUndoing == true || undo?.isRedoing == true }
    private var text: NSString { textView.string as NSString }

    init(_ textView: EditorTextView) {
        self.textView = textView
        view = PropertiesView()
        view.properties = self
        textView.properties = self
    }

    // MARK: Following the note

    func height(ofLine n: Int) -> CGFloat? { heights[n] }

    func reset() {
        (block, count, heights, isRaw) = (nil, 0, [:], false)
        view.reset()
        view.removeFromSuperview()
    }

    /// Call when the text has changed. Returns the lines to style again.
    func update(_ lines: [Line], _ units: [UInt16]) -> Set<Int> {
        let front = lines.prefix { $0.shape.kind == .frontMatter }, old = block
        count = front.count
        if count >= 2, let last = front.last {
            range = NSRange(location: 0, length: last.start + last.shape.contentLength)
            block = PropertyBlock(front.dropFirst().dropLast().map { String(decoding: units[$0.start..<($0.start + $0.shape.contentLength)], as: UTF16.self) })
        } else { (block, range, isRaw) = (nil, NSRange(location: 0, length: 0), false) }
        let caret = textView.selectedRange()
        if block != nil, NSMaxRange(caret) > NSMaxRange(range) { isRaw = false }
        // Written as text, it stays text until the caret leaves it.
        if block != nil, block != old, !isWriting, !isUndoing, textView.window?.firstResponder === textView, caret.location > 0, NSMaxRange(caret) <= NSMaxRange(range) { isRaw = true }
        if isDrawn { view.show(block!, isUndoing: isUndoing) } else { hide() }
        if isDrawn, isUndoing {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isDrawn, self.textView.selectedRange().location < self.body else { return }
                self.textView.setSelectedRange(NSRange(location: self.body, length: 0))
            }
        }
        return changedLines()
    }

    private func changedLines() -> Set<Int> {
        let before = heights
        heights = [:]
        if isDrawn {
            view.fit(room)
            for n in 0..<count { heights[n] = 1 }
            heights[0] = max(1, view.boxHeight + 14 - CGFloat(count - 1))
        }
        return Set(0..<count).filter { heights[$0] != before[$0] }.union(before.keys.filter { heights[$0] == nil && $0 < count })
    }

    private var room: CGFloat { max(160, textView.textContainer!.size.width - 2 * textView.textContainer!.lineFragmentPadding) }

    private func hide() {
        guard view.superview != nil else { return }
        if view.hasKeyboard { textView.window?.makeFirstResponder(textView) }
        view.reset()
        view.removeFromSuperview()
    }

    /// The box is a different size, or shows something else.
    func resize() {
        guard !isWriting else { return }
        let changed = changedLines()
        if !changed.isEmpty { onHeights(Array(changed)) }
        layout()
    }

    /// Lays out once the current change to the text has settled.
    func schedule() {
        guard !isScheduled, block != nil else { return }
        isScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.isScheduled = false
            self?.resize()
        }
    }

    private func layout() {
        guard isDrawn, let manager = textView.layoutManager, let storage = textView.textStorage, storage.length > 0 else { return }
        if view.superview == nil { textView.addSubview(view) }
        let origin = textView.textContainerOrigin, line = manager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil)
        let frame = NSRect(x: origin.x + textView.textContainer!.lineFragmentPadding, y: origin.y + line.minY, width: room, height: view.boxHeight)
        if view.frame != frame { view.frame = frame }
        view.needsDisplay = true
    }

    // MARK: The note's caret

    /// Where the text after the properties starts.
    private var body: Int {
        let end = NSMaxRange(range)
        return min(end >= text.length ? end : NSMaxRange(text.lineRange(for: NSRange(location: end, length: 0))), text.length)
    }

    /// Where a note is opened: under its properties, and under the heading that comes next if there is one.
    var start: Int {
        guard isDrawn else { return 0 }
        var line = text.lineRange(for: NSRange(location: body, length: 0))
        while line.length > 0, NSMaxRange(line) < text.length, text.substring(with: line).allSatisfy(\.isWhitespace) { line = text.lineRange(for: NSRange(location: NSMaxRange(line), length: 0)) }
        guard case .heading = BlockParser.parse(Array(text.substring(with: line).utf16))[0].shape.kind else { return body }
        return NSMaxRange(line)
    }

    func selectionChanged() {
        let caret = textView.selectedRange(), isInside = NSMaxRange(caret) <= NSMaxRange(range)
        guard block != nil, !isWriting, isRaw ? !isInside : isInside && caret.length > 0 && !isUndoing else { return }
        // Something found in the lines is shown where it is in them.
        isRaw.toggle()
        if isDrawn { view.show(block!, isUndoing: false) } else { hide() }
        resize()
    }

    /// Keeps the caret out of the lines while the box is drawn over them. ↑ and ← from the text go to the box.
    func kept(_ new: NSRange, from old: NSRange) -> NSRange {
        let end = NSMaxRange(range)
        guard isDrawn, !isWriting, new.location <= end, new != NSRange(location: end, length: 0) || body != end else { return new }
        // What was undone would be selected. The box shows it instead.
        if isUndoing { return NSRange(location: min(max(old.location, body), text.length), length: 0) }
        guard new.length == 0 else {
            // From within it into the text, only the text. All of it, or something found in it, is left.
            return new.location > 0 && NSMaxRange(new) > end ? NSRange(location: min(body, NSMaxRange(new)), length: max(0, NSMaxRange(new) - body)) : new
        }
        switch textView.tables?.arrival {
        case .below, .end:
            DispatchQueue.main.async { [weak self] in self?.view.enterFromBelow() }
            return old.location >= body ? old : NSRange(location: body, length: 0)
        default: return NSRange(location: body, length: 0)
        }
    }

    /// Whether the note's text may be changed this way. The line after the box is not joined on to it.
    func allows(_ change: NSRange, _ new: String) -> Bool {
        let end = NSMaxRange(range)
        guard isDrawn, !isWriting, !isUndoing, textView.window?.firstResponder === textView else { return true }
        if change == NSRange(location: end, length: 0), new.first?.isNewline == false {
            // Nothing follows the properties yet.
            DispatchQueue.main.async { [weak self] in self?.textView.insertText("\n" + new, replacementRange: change) }
            return false
        }
        guard change.location > 0, change.location <= end, NSMaxRange(change) > end else { return true }
        if new.isEmpty, change.length <= 2 { view.enterFromBelow() }
        return new.first?.isNewline == true
    }

    func toBody() {
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: start, length: 0))
        textView.scrollRangeToVisible(textView.selectedRange())
    }

    func editAsYAML() {
        isRaw = true
        hide()
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: min(text.lineRange(for: NSRange(location: 0, length: 0)).length, NSMaxRange(range)), length: 0))
        resize()
    }

    // MARK: Writing

    /// Writes the properties as they are to be. With none left, the lines round them go too.
    func write(_ new: PropertyBlock) {
        guard block != nil else { return }
        let first = text.lineRange(for: NSRange(location: 0, length: 0)), end = first.length > 4 ? "\r\n" : "\n"
        let isGone = new.lines.allSatisfy { $0.allSatisfy(\.isWhitespace) }
        if isGone { return replace(NSRange(location: 0, length: body), "") }
        let old = text.substring(with: range), written = (["---"] + new.lines + ["---"]).joined(separator: end)
        guard let edit = TextEdit.between(Array(old.utf16), Array(written.utf16)) else { return }
        replace(edit.range, edit.text)
    }

    private func replace(_ range: NSRange, _ new: String) {
        let caret = textView.selectedRange(), shift = new.utf16.count - range.length
        isWriting = true
        textView.breakUndoCoalescing()
        textView.replace(range, with: new)
        let length = text.length, start = min(max(caret.location >= NSMaxRange(range) ? caret.location + shift : caret.location, isDrawn ? body : 0), length)
        textView.setSelectedRange(NSRange(location: start, length: 0))
        isWriting = false
        resize()
    }

    /// Adds those of a template that the note does not have. Lines that are not understood are left alone.
    func add(_ new: PropertyBlock) {
        guard new.isPlain, !new.entries.isEmpty else { return }
        if let block { if block.isPlain { write(block.adding(new)) } } else { replace(NSRange(location: 0, length: 0), (["---"] + new.lines + ["---", ""]).joined(separator: "\n")) }
    }

    /// Starts a new property, with its name to be typed.
    func addProperty() {
        guard textView.isEditable else { return }
        if let block, !block.isPlain { return editAsYAML() }
        if block == nil { replace(NSRange(location: 0, length: 0), "---\n---\n") }
        isRaw = false
        resize()
        textView.scroll(.zero)
        view.addRow()
    }

    /// A new property was given up. An empty box goes away with it.
    func gaveUp() { if block?.entries.isEmpty == true, let block { write(block) } }

    var kinds: PropertyKinds { PropertyKinds(finder) }
}
