import AppKit

/// Draws the tables of a note over the room their lines leave, and keeps them in step with its text. The note itself
/// stays plain Markdown: every change to a cell is written to it at once.
final class TableCoordinator: NSObject, NSTextViewDelegate {
    final class Item {
        var found: MarkdownTable.Found
        /// Shown as the text it is written as, because the caret is typing or finding in that.
        var isRaw = false
        var layout: TableLayout
        var view: TableView?
        init(_ found: MarkdownTable.Found, _ layout: TableLayout) { (self.found, self.layout) = (found, layout) }
    }

    /// How the caret came into a table from the text round it. The places are across the screen.
    enum Arrival { case above(CGFloat), below(CGFloat), start, end }
    var arrival: Arrival?

    unowned let textView: EditorTextView
    let editor = CellEditor.make()
    private(set) lazy var cellCompleter = LinkCompleter(editor)
    /// Styles these lines again, because the room they take has changed.
    var onHeights: ([Int]) -> Void = { _ in }
    private(set) var items: [Item] = []
    private var heights: [Int: CGFloat] = [:]
    private var texts: CellTexts
    var run: TableUndo?
    /// The note is being changed from a table, or its caret moved to follow a cell.
    var isWriting = false, isPlacing = false
    /// The items and the heights of lines are not in step yet.
    private var isUpdating = false
    private var isScheduled = false, isEntering = false
    var undo: UndoManager? { textView.undoManager }

    init(_ textView: EditorTextView, _ styler: Styler) {
        (self.textView, texts) = (textView, CellTexts(styler))
        super.init()
        editor.delegate = self
        textView.tables = self
    }

    // MARK: Following the note

    /// How much room a line leaves for the table it is part of, or nil if its text shows.
    func height(ofLine n: Int) -> CGFloat? { heights[n] }

    func reset() {
        endRun()
        for item in items { remove(item) }
        (items, heights) = ([], [:])
    }

    /// The theme changed, or which links lead somewhere.
    func restyle(_ styler: Styler) {
        texts = CellTexts(styler)
        editor.apply(Theme.current)
        for item in items { measure(item) }
    }

    /// Call when the text has changed. `moved` says where a line that is the same has gone. Returns the lines to style again.
    func update(_ lines: [Line], _ units: [UInt16], _ moved: (Int) -> Int?) -> Set<Int> {
        isUpdating = true
        defer { isUpdating = false }
        if !isWriting { endRun() }
        let all = MarkdownTable.all(in: lines, units), old = items
        var known: [Int: Item] = [:], loose: [Item] = []
        for item in old { if let n = moved(item.found.first), known[n] == nil { known[n] = item } else { loose.append(item) } }
        let hasKeyboard = textView.window?.firstResponder === textView, caret = textView.selectedRange(), isUndoing = undo?.isUndoing == true || undo?.isRedoing == true
        let matched = all.map { known.removeValue(forKey: $0.first) }
        loose = (loose + known.values).sorted { $0.found.first < $1.found.first }
        items = zip(all, matched).map { found, match in
            let match = match ?? (loose.isEmpty ? nil : loose.removeFirst()), isSame = match?.found.table == found.table
            let item = match ?? Item(found, TableLayout(found.table, in: width(found), texts))
            item.found = found
            // Typed as text, it stays text until the caret leaves it.
            if hasKeyboard, !isWriting, !isUndoing, !isSame, Self.contains(found.range, caret) { item.isRaw = true }
            if item.isRaw, !Self.contains(found.range, caret) { item.isRaw = false }
            if match != nil { measure(item) }
            return item
        }
        for item in loose { remove(item) }
        if isUndoing, !isWriting { enterSoon(afterUndo: true) }
        return changedLines(moved)
    }

    private static func contains(_ range: NSRange, _ caret: NSRange) -> Bool { caret.location >= range.location && NSMaxRange(caret) <= NSMaxRange(range) }

    private func changedLines(_ moved: (Int) -> Int?) -> Set<Int> {
        var before: [Int: CGFloat] = [:]
        for (n, height) in heights { if let n = moved(n) { before[n] = height } }
        heights = [:]
        for item in items where !item.isRaw {
            let first = item.found.first, others = CGFloat(item.found.count - 1)
            for n in first..<(first + item.found.count) { heights[n] = 1 }
            heights[first] = max(1, item.layout.height + 9 - others)
        }
        // A line that has come or changed is styled in any case.
        return Set(heights.filter { before[$0.key] != $0.value }.keys).union(before.keys.filter { heights[$0] == nil })
    }

    private func width(_ found: MarkdownTable.Found) -> CGFloat {
        let container = textView.textContainer!
        return max(80, container.size.width - 2 * container.lineFragmentPadding - indent(found) - 1)
    }

    private func indent(_ found: MarkdownTable.Found) -> CGFloat { CGFloat(found.table.prefix.filter { $0 == ">" }.count) * Styler.quoteStep }

    private func measure(_ item: Item) {
        item.layout = TableLayout(item.found.table, in: width(item.found), texts, typing: item.view?.typing)
        item.view?.refresh()
    }

    /// Something about one table is a different size.
    func resize(_ item: Item) {
        measure(item)
        apply()
    }

    private func apply() {
        // A table that goes away takes the keyboard from its cell, which would lead here.
        guard !isWriting, !isUpdating else { return }
        let changed = changedLines { $0 }
        if !changed.isEmpty { onHeights(Array(changed)) }
        layout()
    }

    // MARK: Putting the views in place

    /// Lays out once the current change to the text has settled.
    func schedule() {
        guard !isScheduled, !items.isEmpty else { return }
        isScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isScheduled = false
            // The note may be wider or narrower.
            for item in self.items where item.layout.available != self.width(item.found) { self.measure(item) }
            self.apply()
        }
    }

    func layout() {
        guard !textView.isHiddenOrHasHiddenAncestor, let manager = textView.layoutManager, let container = textView.textContainer, let storage = textView.textStorage, !items.isEmpty else { return }
        let origin = textView.textContainerOrigin, gutter = TableView.gutter
        let visible = textView.visibleRect
        let near = NSRect(x: 0, y: visible.minY - origin.y - 600, width: container.size.width, height: visible.height + 1_200)
        let characters = manager.characterRange(forGlyphRange: manager.glyphRange(forBoundingRect: near, in: container), actualGlyphRange: nil)
        for item in items {
            let range = item.found.range
            guard NSMaxRange(range) <= storage.length else { return } // Out of date. An update follows.
            let isUsed = item.view.map { ($0.window?.firstResponder as? NSView)?.isDescendant(of: $0) == true } == true
            guard !item.isRaw, isUsed || NSIntersectionRange(range, characters).length > 0 else { hide(item); continue }
            show(item)
            let line = manager.lineFragmentRect(forGlyphAt: manager.glyphIndexForCharacter(at: range.location), effectiveRange: nil)
            let frame = NSRect(x: origin.x + container.lineFragmentPadding + indent(item.found) - gutter.left, y: origin.y + line.minY + 3 - gutter.top,
                               width: item.layout.available + 1 + gutter.left + gutter.right, height: item.layout.height + 1 + gutter.top + gutter.bottom)
            if item.view!.frame != frame { item.view!.frame = frame }
        }
    }

    func show(_ item: Item) {
        guard item.view == nil else { return }
        let view = TableView(item, self)
        item.view = view
        textView.addSubview(view)
        view.refresh()
    }

    /// Without the keyboard going anywhere.
    private func hide(_ item: Item) {
        guard let view = item.view else { return }
        if editor.superview === view { editor.removeFromSuperview() }
        view.removeFromSuperview()
        item.view = nil
    }

    private func remove(_ item: Item) {
        let hadKeyboard = item.view.map { ($0.window?.firstResponder as? NSView)?.isDescendant(of: $0) == true } == true
        if hadKeyboard { textView.window?.makeFirstResponder(textView) }
        hide(item)
    }

    // MARK: The note's caret

    /// Call when the note's selection has changed, and the text has not.
    func selectionChanged() {
        textView.showsCaret = drawnItem == nil
        // With the mouse down, the caret is not yet where it is going.
        guard !isPlacing, !isWriting, !textView.isTrackingMouse, !items.isEmpty else { return }
        let caret = textView.selectedRange(), isUndoing = undo?.isUndoing == true || undo?.isRedoing == true
        var isChanged = false
        for item in items {
            let isInside = Self.contains(item.found.range, caret)
            // Something found in a table is shown where it is in the text.
            let isRaw = isInside && (item.isRaw || (caret.length > 0 && !isUndoing))
            if isRaw != item.isRaw { (item.isRaw, isChanged) = (isRaw, true) }
        }
        if isChanged { apply() }
        if caret.length == 0, textView.window?.firstResponder === textView, item(at: caret) != nil { enterSoon() }
    }

    /// The one with the note's own caret behind it.
    private var drawnItem: Item? { item(at: NSRange(location: textView.selectedRange().location, length: 0)) }

    private func item(at caret: NSRange) -> Item? { items.first { !$0.isRaw && Self.contains($0.found.range, caret) } }

    /// Gives the keyboard to the cell the caret is in, once the text view has finished with it.
    private func enterSoon(afterUndo: Bool = false) {
        let arrival = arrival
        guard !isEntering else { return }
        isEntering = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isEntering = false
            let caret = NSRange(location: self.textView.selectedRange().location, length: 0), holder = self.textView.window?.firstResponder
            guard !self.textView.isTrackingMouse, holder === self.textView || (afterUndo && holder === self.editor), !self.textView.hasMarkedText() else { return }
            // After undoing, the caret may be out in the text.
            guard let item = self.item(at: caret) else { if holder === self.editor { self.textView.window?.makeFirstResponder(self.textView) }; return }
            self.enter(item, arrival, at: caret.location)
        }
    }

    private func enter(_ item: Item, _ arrival: Arrival?, at location: Int) {
        let last = item.found.table.last
        switch arrival {
        case .above(let x): edit(item, .init(row: -1, column: column(item, at: x)), .across(x, top: true))
        case .below(let x): edit(item, .init(row: last.row, column: column(item, at: x)), .across(x, top: false))
        case .start: edit(item, .init(row: -1, column: 0), .start)
        case .end: edit(item, last, .end)
        case nil:
            let (cell, place) = cell(at: location, in: item)
            edit(item, cell, .at(place))
        }
    }

    private func column(_ item: Item, at x: CGFloat) -> Int {
        show(item)
        layout()
        guard let view = item.view, let window = view.window else { return 0 }
        return item.layout.cell(at: view.inTable(view.convert(window.convertPoint(fromScreen: NSPoint(x: x, y: 0)), from: nil))).column
    }

    func edit(_ item: Item, _ cell: MarkdownTable.Cell, _ place: TableView.Place) {
        if item.isRaw { item.isRaw = false; apply() }
        show(item)
        layout()
        item.view?.edit(cell, place)
    }
}
