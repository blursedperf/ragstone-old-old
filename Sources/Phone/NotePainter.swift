import UIKit

/// Keeps a note's styling in step with its text: restyles only the lines that an edit changed, and shows the marks
/// beside the caret. Tables show as they are written for now.
final class NotePainter: NSObject, NSTextStorageDelegate {
    private unowned let view: NoteView
    private(set) lazy var properties = NoteProperties(view)
    private var styler = Styler()
    private(set) var units: [UInt16] = []
    private(set) var lines: [Line] = []
    /// The parts of lines that show their marks, by line.
    private var shown: [Int: Set<Range<Int>>] = [:]
    /// The range typed in since the last restyle.
    private var pending: NSRange?
    var hasEdit: Bool { pending != nil }
    var note: URL?
    var finder: FileFinder?
    /// Whether each link leads anywhere, so that each is looked up once.
    private var linkExists: [String: Bool] = [:]

    init(_ view: NoteView) {
        self.view = view
        super.init()
        view.textStorage.delegate = self
        setUp()
        properties.onHeights = { [weak self] in self?.restyle($0) }
    }

    private func setUp() {
        styler = Styler()
        styler.linkExists = { [weak self] in self?.exists($0) ?? true }
        view.typingAttributes = styler.baseAttributes
    }

    private func exists(_ name: String) -> Bool {
        if let known = linkExists[name] { return known }
        guard linkExists.count < 2_000, let note, let finder else { return true }
        let found = name.isEmpty || finder.resolveLink(name, from: note) != nil
        linkExists[name] = found
        return found
    }

    /// Call after the view has been given another text.
    func load() {
        (pending, shown, linkExists) = (nil, [:], [:])
        units = Array(view.text.utf16)
        lines = BlockParser.parse(units)
        _ = properties.update(lines, units)
        restyle(Array(lines.indices))
        view.typingAttributes = styler.baseAttributes
    }

    func themeChanged() {
        setUp()
        _ = properties.update(lines, units)
        restyle(Array(lines.indices))
    }

    /// Files may have come or gone, which changes the look of links.
    func diskChanged() {
        guard view.markedTextRange == nil, pending == nil else { return }
        let old = linkExists
        linkExists = [:]
        guard old.contains(where: { exists($0.key) != $0.value }) else { return }
        restyle(lines.indices.filter { units[lines[$0].range.lowerBound..<lines[$0].range.upperBound].contains(U.lbracket) })
    }

    // MARK: Asking about lines

    func kind(at location: Int) -> LineKind { lines.isEmpty ? .paragraph : lines[LineDiff.index(of: location, in: lines)].shape.kind }

    func embed(at location: Int) -> Embed? { lines.isEmpty ? nil : Styler.embed(lines[LineDiff.index(of: location, in: lines)], units) }

    func location(ofLine n: Int) -> Int? { lines.indices.contains(n) ? lines[n].start : nil }

    /// Where a heading is, by its text without marks, ignoring case.
    func location(ofHeading heading: String) -> Int? {
        NoteFacts(units).headings.first { NoteLink.matches(heading: heading, $0.text) }.flatMap { location(ofLine: $0.line) }
    }

    // MARK: Edits

    func textStorage(_ storage: NSTextStorage, didProcessEditing mask: NSTextStorage.EditActions, range: NSRange, changeInLength delta: Int) {
        guard mask.contains(.editedCharacters) else { return }
        guard let p = pending else { pending = range; return }
        let lo = min(p.location, range.location), hi = min(max(NSMaxRange(p) + delta, NSMaxRange(range)), storage.length)
        pending = NSRange(location: lo, length: max(0, hi - lo))
    }

    func textChanged() {
        // Restyling would break text that a keyboard is still composing.
        guard view.markedTextRange == nil, let edit = pending else { return }
        let old = lines, before = units
        units = Array(view.text.utf16)
        view.undo.add(.init(start: edit.location, old: Array(before[edit.location..<(NSMaxRange(edit) + before.count - units.count)]), new: Array(units[edit.lowerBound..<edit.upperBound])))
        lines = BlockParser.parse(units)
        let (prefix, suffix) = LineDiff.common(old, lines), shift = lines.count - old.count
        var dirty = Set(prefix..<(lines.count - suffix))
        dirty.formUnion(LineDiff.index(of: edit.location, in: lines)...LineDiff.index(of: NSMaxRange(edit), in: lines))
        pending = nil
        dirty.formUnion(properties.update(lines, units))
        let was = Dictionary(shown.compactMap { n, parts in n < prefix ? (n, parts) : n >= old.count - suffix ? (n + shift, parts) : nil }, uniquingKeysWith: { a, _ in a })
        shown = partsAtCaret()
        restyle(Array(dirty.union(changes(from: was))))
        view.typingAttributes = styler.baseAttributes
    }

    func caretMoved() {
        // While an edit is pending, `lines` is out of date. textChanged follows.
        guard pending == nil, view.markedTextRange == nil else { return }
        let before = shown
        shown = partsAtCaret()
        restyle(changes(from: before))
        view.typingAttributes = styler.baseAttributes
    }

    private func changes(from before: [Int: Set<Range<Int>>]) -> [Int] { Set(before.keys).union(shown.keys).filter { before[$0] != shown[$0] } }

    /// Looks only at the lines that hold either end of the selection.
    private func partsAtCaret() -> [Int: Set<Range<Int>>] {
        guard !lines.isEmpty, view.isFirstResponder else { return [:] }
        let r = view.selectedRange
        var found: [Int: Set<Range<Int>>] = [:]
        for n in Set([r.location, NSMaxRange(r)].map { LineDiff.index(of: $0, in: lines) }) {
            let parts = Reveal.parts(of: lines[n], units, touching: r)
            if !parts.isEmpty { found[n] = parts }
        }
        return found
    }

    private func restyle(_ indexes: [Int]) {
        guard !indexes.isEmpty else { return }
        let storage = view.textStorage
        storage.beginEditing()
        for i in indexes { if let height = properties.height(ofLine: i) { styler.reserve(height, for: lines[i], in: storage) } else { styler.apply(lines[i], text: units, showing: shown[i] ?? [], to: storage) } }
        storage.endEditing()
    }
}
