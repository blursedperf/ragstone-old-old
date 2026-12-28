import UIKit

/// Shows a note's properties as a box over the lines they are written on, and writes what is changed in it back to
/// those lines. They show as they are written if they are not understood, or if that is asked for.
final class NoteProperties {
    private unowned let view: NoteView
    let box = PropertiesBox()
    /// Styles these lines again, because the room they take has changed.
    var onHeights: ([Int]) -> Void = { _ in }
    private(set) var block: PropertyBlock?
    /// The lines and the --- round them, without the last line break.
    private var range = NSRange(location: 0, length: 0)
    private var isRaw = false, isWriting = false
    private var count = 0, heights: [Int: CGFloat] = [:], width: CGFloat = 0
    var kinds = PropertyKinds(nil)

    var isDrawn: Bool { block?.isPlain == true && !isRaw }
    private var text: NSString { view.text as NSString }

    init(_ view: NoteView) {
        self.view = view
        box.isHidden = true
        view.addSubview(box)
    }

    func height(ofLine n: Int) -> CGFloat? { heights[n] }

    // MARK: Following the note

    /// Call when the text has changed. Returns the lines to style again.
    func update(_ lines: [Line], _ units: [UInt16]) -> Set<Int> {
        let front = lines.prefix { $0.shape.kind == .frontMatter }
        count = front.count
        if count >= 2, let last = front.last {
            range = NSRange(location: 0, length: last.start + last.shape.contentLength)
            block = PropertyBlock(front.dropFirst().dropLast().map { String(decoding: units[$0.start..<($0.start + $0.shape.contentLength)], as: UTF16.self) })
        } else { (block, range, isRaw) = (nil, NSRange(location: 0, length: 0), false) }
        return fit()
    }

    /// The box may need more room, or less.
    private func fit() -> Set<Int> {
        let before = heights
        heights = [:]
        box.isHidden = !isDrawn
        if isDrawn, let block {
            let room = view.textContainer.size.width - 2 * view.textContainer.lineFragmentPadding
            box.show(block, kinds)
            box.frame = CGRect(x: view.textContainerInset.left + view.textContainer.lineFragmentPadding, y: view.textContainerInset.top, width: max(room, 160), height: 0)
            box.frame.size.height = box.arrange()
            for n in 0..<count { heights[n] = 1 }
            heights[0] = max(1, box.frame.height + 14 - CGFloat(count - 1))
        }
        return Set(0..<count).filter { heights[$0] != before[$0] }.union(before.keys.filter { heights[$0] == nil && $0 < count })
    }

    func resize() {
        let changed = fit()
        if !changed.isEmpty { onHeights(Array(changed)) }
    }

    /// Call when the page has been laid out. Turning the phone changes the width.
    func laidOut() {
        guard width != view.textContainer.size.width else { return }
        width = view.textContainer.size.width
        if block != nil { resize() }
    }

    func showAsText() {
        guard block != nil else { return }
        isRaw = true
        resize()
        view.becomeFirstResponder()
        view.selectedRange = NSRange(location: min(4, NSMaxRange(range)), length: 0)
    }

    // MARK: The note's caret

    /// Where the text after the properties starts.
    private var body: Int {
        let end = NSMaxRange(range)
        return min(end >= text.length ? end : NSMaxRange(text.lineRange(for: NSRange(location: end, length: 0))), text.length)
    }

    /// Keeps the caret out of the lines while the box is drawn over them, and draws it again once the caret has left them.
    func selectionChanged() {
        guard block != nil, !isWriting else { return }
        let now = view.selectedRange
        if isRaw {
            guard now.location >= body, body > NSMaxRange(range) || !view.isFirstResponder else { return }
            isRaw = false
            resize()
        } else if isDrawn, now.location < body {
            view.selectedRange = NSRange(location: body, length: max(0, NSMaxRange(now) - body))
        }
    }

    /// The keyboard has gone, so nobody is typing in the lines.
    func stoppedTyping() {
        guard isRaw else { return }
        isRaw = false
        resize()
    }

    /// Whether the note's text may be changed this way. The line after the box is not joined on to it.
    func allows(_ change: NSRange, _ new: String) -> Bool {
        guard isDrawn, !isWriting else { return true }
        if body == NSMaxRange(range), change.location >= body {
            // Nothing follows the properties yet.
            if new.first?.isNewline == false { DispatchQueue.main.async { [view] in view.replace(change, with: "\n" + new) } }
            return new.first?.isNewline == true
        }
        return change.location >= body
    }

    // MARK: Writing

    /// Writes the properties as they are to be. With none left, the lines round them go too.
    func write(_ new: PropertyBlock) {
        guard block?.isPlain == true else { return }
        let end = text.lineRange(for: NSRange(location: 0, length: 0)).length > 4 ? "\r\n" : "\n"
        if new.lines.allSatisfy({ $0.allSatisfy(\.isWhitespace) }) { return replace(NSRange(location: 0, length: body), "") }
        let written = (["---"] + new.lines + ["---"]).joined(separator: end)
        guard let edit = TextEdit.between(Array(text.substring(with: range).utf16), Array(written.utf16)) else { return }
        replace(edit.range, edit.text)
    }

    /// Gives a property a value, with the lines round it if it is the note's first.
    func set(_ name: String, to value: Property.Value) {
        if let block { return write(block.setting(name, to: value)) }
        replace(NSRange(location: 0, length: 0), (["---"] + PropertyBlock([]).setting(name, to: value).lines + ["---", ""]).joined(separator: "\n"))
    }

    private func replace(_ range: NSRange, _ new: String) {
        let caret = view.selectedRange.location, place = view.contentOffset
        isWriting = true
        view.replace(range, with: new)
        isWriting = false
        let moved = caret >= NSMaxRange(range) ? caret + new.utf16.count - range.length : caret
        view.selectedRange = NSRange(location: min(max(moved, isDrawn ? body : 0), text.length), length: 0)
        view.setContentOffset(place, animated: false)
    }
}
