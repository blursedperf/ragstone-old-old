import AppKit

/// Shows the databases of a note in place of the lines they are written on, and keeps the two in step.
final class NoteDatabases {
    final class Item: DatabasePlace {
        fileprivate(set) var found: NoteDatabase
        let database: DatabaseController, card: DatabaseCard
        /// Shown as the text it is written as, because the caret is typing or finding in that.
        fileprivate(set) var isRaw = false
        fileprivate var height: CGFloat
        fileprivate weak var owner: NoteDatabases?

        fileprivate init(_ found: NoteDatabase, _ url: URL, _ owner: NoteDatabases) {
            (self.found, self.owner) = (found, owner)
            database = DatabaseController(url)
            card = DatabaseCard(database)
            card.isHidden = true
            height = 300
            database.host = owner.host
            database.place = self
            var name: String?
            if case .file(_, let view) = found.source { name = view } else { database.isBlock = true }
            var buttons = [PlannerButton("text", "", symbol: "chevron.left.forwardslash.chevron.right", .bare, tip: "Show how it is written") { [weak self] in self.map { $0.owner?.showText($0) } }]
            if !database.isBlock { buttons.insert(PlannerButton("open", "", symbol: "arrow.up.right.square", .bare, tip: "Open “\(url.deletingPathExtension().lastPathComponent)” in a tab") { [weak self] in self.map { $0.owner?.open($0) } }, at: 0) }
            database.bar.add(buttons)
            database.start(name)
        }

        var text: String { if case .block(let text, _) = found.source { text.replacingOccurrences(of: "\r\n", with: "\n") } else { "" } }
        func write(_ text: String) { owner?.write(text, to: self) }
        func fit() { owner?.schedule() }
        func leave(after: Bool) { owner?.leave(self, after: after) }
        var hasKeyboard: Bool { database.hasKeyboard }
    }

    unowned let textView: EditorTextView
    weak var host: DatabaseHost?
    var finder: FileFinder?, note: URL?
    /// Styles these lines again, because the room they take has changed.
    var onHeights: ([Int]) -> Void = { _ in }
    private(set) var items: [Item] = []
    private var heights: [Int: CGFloat] = [:]
    private var resolved: [String: URL?] = [:]
    private var isWriting = false, isScheduled = false
    private var isUndoing: Bool { textView.undoManager?.isUndoing == true || textView.undoManager?.isRedoing == true }
    private var text: NSString { textView.string as NSString }
    private var hasKeyboard: Bool { textView.window?.firstResponder === textView }

    init(_ textView: EditorTextView) {
        self.textView = textView
        textView.databases = self
    }

    // MARK: Following the note

    func height(ofLine n: Int) -> CGFloat? { heights[n] }

    func reset() {
        for item in items { remove(item) }
        (items, heights, resolved) = ([], [:], [:])
    }

    private func url(_ found: NoteDatabase) -> URL? {
        guard case .file(let name, _) = found.source else { return note }
        if let known = resolved[name] { return known }
        let url = note.flatMap { finder?.resolve(name, from: $0) }
        resolved[name] = .some(url)
        return url
    }

    /// Call when the text has changed. `moved` says where a line that is the same has gone. Returns the lines to style again.
    func update(_ lines: [Line], _ units: [UInt16], _ moved: (Int) -> Int?) -> Set<Int> {
        // A file that is not there is left to the other embeds, which say so.
        let all = host == nil ? [] : NoteDatabase.all(in: lines, units).compactMap { found in url(found).map { (found, $0) } }
        if all.isEmpty, items.isEmpty { return [] }
        var old = items
        func take(_ url: URL, _ found: NoteDatabase, where fits: (Item) -> Bool) -> Item? {
            var isBlock = false
            if case .block = found.source { isBlock = true }
            return old.firstIndex { $0.database.isBlock == isBlock && $0.database.url == url && fits($0) }.map { old.remove(at: $0) }
        }
        let still = all.map { found, url in take(url, found) { moved($0.found.first) == found.first } }
        let caret = textView.selectedRange()
        items = zip(all, still).map { new, item in
            let item = item ?? take(new.1, new.0) { _ in true }, was = item?.found.source
            let now = item ?? Item(new.0, new.1, self)
            now.found = new.0
            // Typed as text, it stays text until the caret leaves it.
            let isInside = DrawnLines.contains(new.0.range, caret)
            if hasKeyboard, !isWriting, !isUndoing, !Self.isSame(was, new.0.source), isInside { now.isRaw = true }
            if !isInside { now.isRaw = false }
            if item != nil, !isWriting, !now.isRaw { read(now, was) }
            return now
        }
        for item in old { remove(item) }
        return changedLines(moved)
    }

    private static func isSame(_ a: NoteDatabase.Source?, _ b: NoteDatabase.Source) -> Bool {
        if case .block(let a, _)? = a, case .block(let b, _) = b { a == b } else { a == b }
    }

    /// What is written may say something else now.
    private func read(_ item: Item, _ was: NoteDatabase.Source? = nil) {
        if item.database.isBlock { _ = item.database.diskChanged() } else if case .file(_, let view) = item.found.source, was != item.found.source { item.database.choose(named: view) }
    }

    /// The files may have changed, or come and gone. Returns the lines to style again.
    func diskChanged(_ lines: [Line], _ units: [UInt16]) -> Set<Int> {
        resolved = [:]
        let changed = update(lines, units) { $0 }
        for item in items where !item.database.isBlock { _ = item.database.diskChanged() }
        schedule()
        return changed
    }

    private func changedLines(_ moved: (Int) -> Int?) -> Set<Int> {
        var before: [Int: CGFloat] = [:]
        for (n, height) in heights { if let n = moved(n) { before[n] = height } }
        heights = [:]
        for item in items where !item.isRaw {
            let first = item.found.first
            for n in first..<(first + item.found.count) { heights[n] = 1 }
            heights[first] = max(1, item.height + 14 - CGFloat(item.found.count - 1))
        }
        return Set(heights.filter { before[$0.key] != $0.value }.keys).union(before.keys.filter { heights[$0] == nil })
    }

    // MARK: Putting them in place

    /// Lays out once the current change to the text has settled.
    func schedule() {
        guard !isScheduled, !items.isEmpty else { return }
        isScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.isScheduled = false
            self?.apply()
        }
    }

    private func apply() {
        guard !isWriting else { return }
        layout()
        for item in items { item.height = item.database.height }
        let changed = changedLines { $0 }
        guard !changed.isEmpty else { return }
        onHeights(Array(changed))
        layout()
    }

    private func layout() {
        guard !textView.isHiddenOrHasHiddenAncestor, let manager = textView.layoutManager, let container = textView.textContainer, let storage = textView.textStorage else { return }
        let origin = textView.textContainerOrigin, visible = textView.visibleRect, pad = container.lineFragmentPadding
        let near = NSRect(x: 0, y: visible.minY - origin.y - 600, width: container.size.width, height: visible.height + 1_200)
        let characters = manager.characterRange(forGlyphRange: manager.glyphRange(forBoundingRect: near, in: container), actualGlyphRange: nil)
        for item in items {
            let range = item.found.range
            guard NSMaxRange(range) <= storage.length else { return } // Out of date. An update follows.
            guard !item.isRaw, item.hasKeyboard || NSIntersectionRange(range, characters).length > 0 else { hide(item); continue }
            let line = manager.lineFragmentRect(forGlyphAt: manager.glyphIndexForCharacter(at: range.location), effectiveRange: nil)
            let frame = NSRect(x: origin.x + pad, y: origin.y + line.minY + 5, width: max(80, container.size.width - 2 * pad), height: item.height)
            if item.card.frame != frame { item.card.frame = frame }
            if item.card.superview == nil { textView.addSubview(item.card) }
            // It works out what to show as it comes into view.
            if item.card.isHidden { item.card.isHidden = false }
        }
    }

    private func hide(_ item: Item) {
        if item.hasKeyboard { textView.window?.makeFirstResponder(textView) }
        item.card.isHidden = true
    }

    private func remove(_ item: Item) {
        item.database.grid.finishTyping(saving: false)
        item.database.closePanel()
        hide(item)
        item.card.removeFromSuperview()
    }

    // MARK: The note's caret

    /// Call when the note's selection has changed, and the text has not.
    func selectionChanged() {
        guard !isWriting, !textView.isTrackingMouse, !items.isEmpty else { return }
        let caret = textView.selectedRange()
        var isChanged = false
        for item in items {
            // Something found in the text is shown where it is in it.
            let isRaw = DrawnLines.contains(item.found.range, caret) && (item.isRaw || (caret.length > 0 && !isUndoing))
            guard isRaw != item.isRaw else { continue }
            (item.isRaw, isChanged) = (isRaw, true)
            if !isRaw { read(item) }
        }
        if isChanged { apply() }
    }

    private var drawn: [Item] { items.filter { !$0.isRaw } }

    /// Keeps the caret out of the lines that databases are drawn over. The arrow keys go into the database instead.
    func kept(_ new: NSRange, from old: NSRange) -> NSRange {
        guard !isWriting, !items.isEmpty else { return new }
        if new.length > 0, !isUndoing { return DrawnLines.snapped(new, from: old, round: drawn.map(\.found.range), byMouse: textView.isTrackingMouse) }
        guard let item = drawn.first(where: { DrawnLines.contains($0.found.range, new) }) else { return new }
        let isBelow: Bool
        switch textView.tables?.arrival {
        case .above, .start: isBelow = false
        case .below, .end: isBelow = true
        case nil: return NSRange(location: outside(new.location), length: 0)
        }
        DispatchQueue.main.async { [weak self, weak item] in item.map { self?.enter($0, fromBelow: isBelow) } }
        return drawn.contains { DrawnLines.contains($0.found.range, old) } ? NSRange(location: outside(new.location), length: 0) : old
    }

    /// The nearest place that is not in a database: below it, or above if it ends the note.
    func outside(_ location: Int) -> Int {
        var place = location
        for item in drawn where DrawnLines.contains(item.found.range, NSRange(location: place, length: 0)) {
            let end = NSMaxRange(item.found.range)
            guard end < text.length else { return drawn.contains { $0 !== item && NSMaxRange($0.found.range) == item.found.range.location - 1 } ? end : max(0, item.found.range.location - 1) }
            place = NSMaxRange(text.lineRange(for: NSRange(location: end, length: 0)))
        }
        return place
    }

    /// Whether the note's text may be changed this way. Joining a line to a database would break it.
    func allows(_ range: NSRange, _ new: String) -> Bool {
        guard !isWriting, hasKeyboard, !isUndoing else { return true }
        for item in drawn {
            guard let side = DrawnLines.joined(item.found.range, by: range, new, in: text) else { continue }
            if new.isEmpty, range.length <= 2 { enter(item, fromBelow: side == .below) } else if side == .below, range.location == text.length {
                // Nothing follows it yet.
                DispatchQueue.main.async { [weak self] in self?.textView.insertText("\n" + new, replacementRange: range) }
            } else { NSSound.beep() }
            return false
        }
        return true
    }

    func enter(_ item: Item, fromBelow: Bool) {
        apply()
        item.card.isHidden = false
        item.database.enter(fromBelow: fromBelow)
    }

    private func leave(_ item: Item, after: Bool) {
        // Straight under the note's properties, those are next.
        if !after, let box = textView.properties, box.isDrawn, item.found.range.location <= NSMaxRange(box.range) + 2 { return box.view.enterFromBelow() }
        textView.goPast(item.found.range, lineBreak, after: after)
    }

    private func showText(_ item: Item) {
        item.database.close()
        item.isRaw = true
        var place = NSMaxRange(item.found.range)
        if case .block(_, let inside) = item.found.source { place = item.found.range.location + inside.location }
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: place, length: 0))
        apply()
        textView.scrollRangeToVisible(textView.selectedRange())
    }

    private func open(_ item: Item) {
        if let path = finder?.relativePath(item.database.url) { host?.openNote(path, inSameTab: false) }
    }

    // MARK: Writing

    private var lineBreak: String { text.range(of: "\r\n").location == NSNotFound ? "\n" : "\r\n" }

    private func write(_ new: String, to item: Item) {
        guard case .block(_, let inside) = item.found.source else { return }
        let range = NSRange(location: item.found.range.location + inside.location, length: inside.length), end = lineBreak
        let written = end == "\n" ? new : new.replacingOccurrences(of: "\n", with: end)
        guard let edit = TextEdit.between(Array(text.substring(with: range).utf16), Array(written.utf16)) else { return }
        let caret = textView.selectedRange(), shift = caret.location >= NSMaxRange(range) ? edit.text.utf16.count - edit.range.length : 0
        isWriting = true
        defer { isWriting = false }
        textView.breakUndoCoalescing()
        textView.replace(NSRange(location: range.location + edit.range.location, length: edit.range.length), with: edit.text)
        textView.setSelectedRange(NSRange(location: caret.location + shift, length: caret.length))
    }

    /// Puts one in at the caret, on lines of its own, and goes to its Filter button.
    func insert(_ lines: [String]) {
        guard textView.isEditable else { return NSSound.beep() }
        resolved = [:]
        textView.window?.makeFirstResponder(textView)
        isWriting = true
        let start = textView.insertLines(lines)
        isWriting = false
        guard let item = items.first(where: { $0.found.range.location == start }) else { return }
        textView.setSelectedRange(NSRange(location: outside(start), length: 0))
        enter(item, fromBelow: false)
    }
}
