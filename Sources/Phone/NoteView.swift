import UIKit
import UniformTypeIdentifiers

/// Where a note is read and typed. Its text is the file's own, and marks are only hidden while it is drawn.
final class NoteView: UITextView {
    /// Text was changed by something here other than the keyboard.
    var onChange: () -> Void = {}
    var onFollow: (NoteLink) -> Void = { _ in }
    var onOpen: (Embed) -> Void = { _ in }
    var onLayout: () -> Void = {}
    /// The file embedded by the line at a place in the text.
    var embedAt: (Int) -> Embed? = { _ in nil }
    private let storage: NSTextStorage
    private let taps = TapRule()
    let undo = NoteUndo()
    override var undoManager: UndoManager? { undo }

    init() {
        storage = NSTextStorage()
        let layout = MarkdownLayoutManager(), container = NSTextContainer(size: CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        storage.addLayoutManager(layout)
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        super.init(frame: .zero, textContainer: container)
        textContainerInset = UIEdgeInsets(top: 16, left: 15, bottom: 80, right: 15)
        alwaysBounceVertical = true
        keyboardDismissMode = .interactive
        isFindInteractionEnabled = true
        adjustsFontForContentSizeCategory = false
        harden()
        undo.onApply = { [weak self] in self?.put($0) }
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.delegate = taps
        taps.wants = { [weak self] in self?.target(at: $0) != nil }
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { nil }

    /// Off: whatever would change what is typed into something else, find links in it, or hand it to another service.
    private func harden() {
        allowsEditingTextAttributes = false
        dataDetectorTypes = []
        smartQuotesType = .no
        smartDashesType = .no
        smartInsertDeleteType = .no
        writingToolsBehavior = .none
        inlinePredictionType = .no
        textContentType = nil
    }

    func apply(_ theme: Theme) {
        backgroundColor = theme.color(.background)
        tintColor = theme.color(.accent)
        indicatorStyle = .default
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout()
    }

    /// A finger that lands on a button in the note can still scroll it.
    override func touchesShouldCancel(in view: UIView) -> Bool { true }

    // MARK: Changing text

    /// Changes exactly this and nothing else, and can be undone. The caret goes to the end of it. UITextView's own way,
    /// `replace(_:withText:)`, is not used, because without the keyboard it can turn dashes and quotes nearby into
    /// others, whatever `harden` says.
    func replace(_ range: NSRange, with text: String) {
        undo.isMade = true
        put(TextEdit(range: range, text: text))
        undo.isMade = false
    }

    private func put(_ edit: TextEdit) {
        guard edit.range.location >= 0, NSMaxRange(edit.range) <= storage.length else { return }
        inputDelegate?.textWillChange(self)
        storage.replaceCharacters(in: edit.range, with: NSAttributedString(string: edit.text, attributes: typingAttributes))
        inputDelegate?.textDidChange(self)
        selectedRange = NSRange(location: edit.range.location + edit.text.utf16.count, length: 0)
        onChange()
    }

    /// The line the caret is on, without its line break.
    var caretLine: (range: NSRange, text: String) {
        let ns = text as NSString
        var start = 0, end = 0
        ns.getLineStart(&start, end: nil, contentsEnd: &end, for: NSRange(location: min(selectedRange.location, ns.length), length: 0))
        let range = NSRange(location: start, length: end - start)
        return (range, ns.substring(with: range))
    }

    /// Changes the caret's line, and keeps the caret beside the same text.
    func changeLine(_ change: (String) -> String) {
        let (range, old) = caretLine, new = change(old), caret = selectedRange.location
        guard new != old else { return }
        replace(range, with: new)
        let end = range.location + new.utf16.count
        selectedRange = NSRange(location: min(max(caret + new.utf16.count - old.utf16.count, range.location), end), length: 0)
    }

    /// Puts a mark on both sides of what is selected, or takes it off.
    func wrap(_ mark: String) {
        let r = selectedRange, n = mark.utf16.count, ns = text as NSString
        let outer = NSRange(location: r.location - n, length: r.length + 2 * n), inner = ns.substring(with: r)
        if outer.location >= 0, NSMaxRange(outer) <= ns.length, ns.substring(with: outer) == mark + inner + mark,
           // "*" next to another "*" belongs to bold, not italic.
           n == 2 || outer.location == 0 || ns.substring(with: NSRange(location: outer.location - 1, length: 1)) != "*" {
            replace(outer, with: inner)
            selectedRange = NSRange(location: outer.location, length: r.length)
        } else {
            replace(r, with: mark + inner + mark)
            selectedRange = NSRange(location: r.location + n, length: r.length)
        }
    }

    override func toggleBoldface(_ sender: Any?) { wrap("**") }
    override func toggleItalics(_ sender: Any?) { wrap("*") }

    // MARK: The caret

    /// As tall as the letters beside it, and not the space between lines as well.
    override func caretRect(for position: UITextPosition) -> CGRect {
        var box = super.caretRect(for: position)
        let place = offset(from: beginningOfDocument, to: position), isAtEnd = place >= storage.length
        let font = (storage.length == 0 ? nil : storage.attribute(.font, at: isAtEnd ? storage.length - 1 : place, effectiveRange: nil) as? UIFont) ?? typingAttributes[.font] as? UIFont
        guard let font, box.height > font.lineHeight else { return box }
        // On an empty last line there are no letters to measure from.
        let glyph = isAtEnd ? layoutManager.numberOfGlyphs - 1 : layoutManager.glyphIndexForCharacter(at: place)
        let line = glyph >= 0 && glyph < layoutManager.numberOfGlyphs ? layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil) : .null
        let y = box.midY - textContainerInset.top
        if line.minY <= y, y <= line.maxY {
            box.origin.y = textContainerInset.top + line.minY + layoutManager.location(forGlyphAt: glyph).y - font.ascender
        }
        box.size.height = font.lineHeight
        return box
    }

    // MARK: Boxes and links

    /// The character under a point, or nil if the point is beside the text.
    func character(at point: CGPoint) -> Int? {
        guard storage.length > 0 else { return nil }
        let p = CGPoint(x: point.x - textContainerInset.left, y: point.y - textContainerInset.top)
        let glyph = layoutManager.glyphIndex(for: p, in: textContainer)
        // A finger is less exact than a pointer.
        guard layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer).insetBy(dx: -8, dy: -6).contains(p) else { return nil }
        let c = layoutManager.characterIndexForGlyph(at: glyph)
        return c < storage.length ? c : nil
    }

    private enum Target { case box(Int), link(NoteLink), embed(Embed) }

    private func target(at point: CGPoint) -> Target? {
        guard let c = character(at: point) else { return nil }
        if storage.attribute(.mdCheckbox, at: c, effectiveRange: nil) != nil { return .box(c) }
        // A link that is being edited shows its marks, and a tap there places the caret.
        if let mark = storage.attribute(.mdLink, at: c, effectiveRange: nil) as? LinkMark { return mark.needsCommand ? nil : .link(mark.target) }
        if isFirstResponder, NSLocationInRange(c, NSRange(location: caretLine.range.location, length: caretLine.range.length + 1)) { return nil }
        return embedAt(c).map(Target.embed)
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) { act(at: tap.location(in: self)) }

    /// Returns false if there is nothing to act on.
    @discardableResult
    func act(at point: CGPoint) -> Bool {
        switch target(at: point) {
        case .box(let c): toggleBox(at: c)
        case .link(let link): onFollow(link)
        case .embed(let embed): onOpen(embed)
        case nil: return false
        }
        return true
    }

    private func toggleBox(at c: Int) {
        let ns = text as NSString, before = selectedRange
        var start = 0, end = 0
        ns.getLineStart(&start, end: nil, contentsEnd: &end, for: NSRange(location: c, length: 0))
        let range = NSRange(location: start, length: end - start)
        guard let new = TaskLine.changed(ns.substring(with: range), .toggle(stamp: nil)) else { return }
        replace(range, with: new)
        selectedRange = NSRange(location: min(before.location, storage.length), length: 0)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    // MARK: The clipboard

    /// For this phone only, so that Universal Clipboard does not send it to other devices.
    override func copy(_ sender: Any?) {
        guard selectedRange.length > 0 else { return }
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: (text as NSString).substring(with: selectedRange)]], options: [.localOnly: true])
    }

    override func cut(_ sender: Any?) {
        guard selectedRange.length > 0 else { return }
        copy(sender)
        replace(selectedRange, with: "")
    }

    /// Leaves out Look Up, Translate, Search Web and Share, which hand text to other services.
    private static let allowed: [Selector] = [#selector(cut(_:)), #selector(copy(_:)), #selector(paste(_:)), #selector(select(_:)), #selector(selectAll(_:)),
                                              #selector(toggleBoldface(_:)), #selector(toggleItalics(_:)), #selector(find(_:)), #selector(findNext(_:)), #selector(findPrevious(_:))]
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { Self.allowed.contains(action) && super.canPerformAction(action, withSender: sender) }
}

/// Lets the tap for boxes and links have only touches on those. It is kept apart from the text view, which answers the
/// same questions for its own scrolling.
private final class TapRule: NSObject, UIGestureRecognizerDelegate {
    var wants: (CGPoint) -> Bool = { _ in false }
    func gestureRecognizer(_ own: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { own.view.map { wants(touch.location(in: $0)) } ?? false }
    /// Placing the caret waits to see whether it is a tap on a box. Scrolling does not.
    func gestureRecognizer(_ own: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { !(other is UIPanGestureRecognizer) }
}
