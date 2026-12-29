import AppKit

/// Keeps a note's styling in step with its text: restyles only the lines that an edit
/// changed, and shows the marks beside the caret.
final class NoteRenderer: NSObject, NSTextStorageDelegate {
    let embeds: EmbedCoordinator
    let tables: TableCoordinator
    let properties: PropertiesCoordinator
    let databases: NoteDatabases
    let cites: CiteCoordinator
    /// Text was changed: where the new text is, and how much longer it is than the old.
    var onEdit: (NSRange, Int) -> Void = { _, _ in }
    private unowned let textView: EditorTextView
    private var styler = Styler()
    private var units: [UInt16] = []
    private var lines: [Line] = []
    /// The parts of lines that show their marks, by line. Lines with none are left out.
    private var shown: [Int: Set<Range<Int>>] = [:]
    /// The range typed in since the last restyle.
    private var pendingEdit: NSRange?

    private var note: URL?
    private var finder: FileFinder?
    /// Whether each link leads anywhere, so that each is looked up once.
    private var linkExists: [String: Bool] = [:]
    private static let linkLimit = 2_000

    init(_ textView: EditorTextView) {
        self.textView = textView
        embeds = EmbedCoordinator(textView)
        tables = TableCoordinator(textView, styler)
        properties = PropertiesCoordinator(textView)
        databases = NoteDatabases(textView)
        cites = CiteCoordinator(textView)
        super.init()
        textView.textStorage?.delegate = self
        cites.properties = { [weak self] in self?.properties.block }
        setUpStyler()
    }

    private func setUpStyler() {
        styler.embedHeight = { [weak self] in self?.embeds.height($0) ?? 0 }
        styler.linkExists = { [weak self] in self?.exists($0) ?? true }
        tables.onHeights = { [weak self] in self?.restyle($0) }
        properties.onHeights = tables.onHeights
        databases.onHeights = tables.onHeights
        tables.restyle(styler)
        if properties.isDrawn { properties.view.changed() }
        textView.typingAttributes = styler.baseAttributes
    }

    // MARK: Whole note

    /// Call after the text view has been given the text of another note.
    func load(note: URL?, finder: FileFinder?) {
        self.note = note
        self.finder = finder
        textView.typingAttributes = styler.baseAttributes
        pendingEdit = nil
        shown = [:]
        linkExists = [:]
        embeds.reset(note: note, finder: finder)
        tables.reset()
        properties.finder = finder
        properties.reset()
        (databases.note, databases.finder) = (note, finder)
        databases.reset()
        units = Self.units(of: textView.string)
        lines = BlockParser.parse(units)
        embeds.update(lines, units)
        _ = tables.update(lines, units) { _ in nil }
        _ = properties.update(lines, units)
        _ = databases.update(lines, units) { _ in nil }
        restyle(Array(lines.indices))
        if properties.start > 0 { textView.setSelectedRange(NSRange(location: properties.start, length: 0)) }
        let caret = textView.selectedRange().location, place = databases.outside(caret)
        if place != caret { textView.setSelectedRange(NSRange(location: place, length: 0)) }
        updateActiveLines()
        cites.reset()
    }

    func themeChanged() {
        styler = Styler()
        setUpStyler()
        restyle(Array(lines.indices))
    }

    /// Files may have come or gone, which changes embeds and the look of links.
    func diskChanged() {
        guard !textView.hasMarkedText(), pendingEdit == nil else { return }
        restyle(Array(databases.diskChanged(lines, units).union(embeds.diskChanged())))
        let old = linkExists
        linkExists = [:]
        if old.contains(where: { exists($0.key) != $0.value }) {
            tables.restyle(styler)
            restyle(lines.indices.filter { i in units[lines[i].range.lowerBound..<lines[i].range.upperBound].contains(U.lbracket) })
        }
    }

    private func exists(_ name: String) -> Bool {
        if let known = linkExists[name] { return known }
        guard linkExists.count < Self.linkLimit, let note, let finder else { return true }
        let found = name.isEmpty || finder.resolveLink(name, from: note) != nil
        linkExists[name] = found
        return found
    }

    private static func units(of string: String) -> [UInt16] {
        let ns = string as NSString
        return Array(unsafeUninitializedCapacity: ns.length) { buffer, count in
            if let base = buffer.baseAddress { ns.getCharacters(base, range: NSRange(location: 0, length: ns.length)) }
            count = ns.length
        }
    }

    // MARK: Asking about lines

    func kind(at location: Int) -> LineKind {
        lines.isEmpty ? .paragraph : lines[LineDiff.index(of: location, in: lines)].shape.kind
    }

    /// Where a heading is, by its text without marks, ignoring case.
    func location(ofHeading heading: String) -> Int? {
        lines.first { line in
            guard case .heading = line.shape.kind else { return false }
            let body = Array(units[(line.start + line.shape.bodyStart)..<(line.start + line.shape.contentLength)])
            let styles = InlineParser.styles(for: body)
            let shown = String(decoding: body.indices.filter { !styles[$0].contains(.syntax) }.map { body[$0] }, as: UTF16.self)
            return NoteLink.matches(heading: heading, shown)
        }?.start
    }

    func location(ofLine n: Int) -> Int? { lines.indices.contains(n) ? lines[n].start : nil }

    // MARK: Edits

    func textStorage(_ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions,
                     range: NSRange, changeInLength delta: Int) {
        guard mask.contains(.editedCharacters) else { return }
        if let p = pendingEdit {
            let lo = min(p.location, range.location)
            let hi = min(max(NSMaxRange(p) + delta, NSMaxRange(range)), storage.length)
            pendingEdit = NSRange(location: lo, length: max(0, hi - lo))
        } else {
            pendingEdit = range
        }
        onEdit(range, delta)
    }

    func textChanged() {
        // Restyling would break text that an input method is still composing.
        guard !textView.hasMarkedText() else { return }
        let old = lines
        units = Self.units(of: textView.string)
        lines = BlockParser.parse(units)
        embeds.update(lines, units)
        let (prefix, suffix) = LineDiff.common(old, lines)
        var dirty = Set(prefix..<(lines.count - suffix))
        if let edit = pendingEdit {
            dirty.formUnion(LineDiff.index(of: edit.location, in: lines)...LineDiff.index(of: NSMaxRange(edit), in: lines))
        }
        pendingEdit = nil

        let shift = lines.count - old.count
        let moved = { (i: Int) -> Int? in i < prefix ? i : i >= old.count - suffix ? i + shift : nil }
        dirty.formUnion(tables.update(lines, units, moved))
        dirty.formUnion(properties.update(lines, units))
        dirty.formUnion(databases.update(lines, units, moved))
        let before = Dictionary(shown.compactMap { n, parts in moved(n).map { ($0, parts) } }, uniquingKeysWith: { a, _ in a })
        shown = partsAtSelection()
        restyle(Array(dirty.union(changes(from: before))))
        cites.textChanged()
        textView.typingAttributes = styler.baseAttributes
    }

    func selectionChanged() {
        if !textView.isTrackingMouse { updateActiveLines() }
        textView.typingAttributes = styler.baseAttributes
    }

    func updateActiveLines() {
        // While an edit is pending, `lines` is out of date. textChanged follows.
        guard pendingEdit == nil, !textView.hasMarkedText() else { return }
        tables.selectionChanged()
        properties.selectionChanged()
        databases.selectionChanged()
        cites.selectionChanged()
        let before = shown
        shown = partsAtSelection()
        restyle(changes(from: before))
    }

    private func changes(from before: [Int: Set<Range<Int>>]) -> [Int] {
        Set(before.keys).union(shown.keys).filter { before[$0] != shown[$0] }
    }

    /// Looks only at the lines that hold either end of the selection, so that selecting a whole note does not restyle it.
    private func partsAtSelection() -> [Int: Set<Range<Int>>] {
        guard !lines.isEmpty, textView.window?.firstResponder === textView else { return [:] }
        let r = textView.selectedRange()
        var found: [Int: Set<Range<Int>>] = [:]
        for n in [LineDiff.index(of: r.location, in: lines), LineDiff.index(of: NSMaxRange(r), in: lines)] where found[n] == nil {
            let parts = Reveal.parts(of: lines[n], units, touching: r)
            if !parts.isEmpty { found[n] = parts }
        }
        return found
    }

    private func restyle(_ indexes: [Int]) {
        guard let storage = textView.textStorage, !indexes.isEmpty else { return }
        storage.beginEditing()
        for i in indexes {
            if let height = tables.height(ofLine: i) ?? properties.height(ofLine: i) ?? databases.height(ofLine: i) { styler.reserve(height, for: lines[i], in: storage) } else { styler.apply(lines[i], text: units, showing: shown[i] ?? [], to: storage) }
        }
        storage.endEditing()
        embeds.schedule()
        tables.schedule()
        properties.schedule()
        databases.schedule()
    }
}
