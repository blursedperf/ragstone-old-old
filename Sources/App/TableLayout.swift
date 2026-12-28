import AppKit

/// The sizes of a table's rows and columns, and the text in its cells.
struct TableLayout {
    static let padding = NSSize(width: 9, height: 5)
    private static let leastColumn: CGFloat = 44

    let table: MarkdownTable
    /// What it was made to fit. It can be wider.
    let available: CGFloat
    private(set) var widths: [CGFloat] = []
    /// The headings first.
    private(set) var heights: [CGFloat] = []
    /// Where each starts, and after them where the last ends.
    private(set) var columns: [CGFloat] = [0]
    private(set) var rows: [CGFloat] = [0]
    private let texts: CellTexts
    /// The cell being typed in, and what is in it.
    private let typing: (cell: MarkdownTable.Cell, text: String)?

    var width: CGFloat { columns.last! }
    var height: CGFloat { rows.last! }

    init(_ table: MarkdownTable, in available: CGFloat, _ texts: CellTexts, typing: (cell: MarkdownTable.Cell, text: String)? = nil) {
        (self.table, self.available, self.texts, self.typing) = (table, available, texts, typing)
        let all = -1..<table.rows.count, pad = Self.padding
        let sizes = all.map { r in table.header.indices.map { entry(.init(row: r, column: $0)).size } }
        let natural = table.header.indices.map { c in max(Self.leastColumn, (sizes.map { $0[c].width }.max() ?? 0) + 2 * pad.width) }
        widths = natural.reduce(0, +) <= available ? natural : shrunk(natural, to: available)
        heights = all.map { r in
            2 * pad.height + (table.header.indices.map { c -> CGFloat in
                let size = sizes[r + 1][c], room = widths[c] - 2 * pad.width
                return size.width <= room ? size.height : texts.height(of: entry(.init(row: r, column: c)), in: room)
            }.max() ?? 0)
        }
        for w in widths { columns.append(columns.last! + w) }
        for h in heights { rows.append(rows.last! + h) }
    }

    private func entry(_ cell: MarkdownTable.Cell) -> CellTexts.Entry {
        let isTyping = typing?.cell == cell
        return texts.entry(isTyping ? typing!.text : table[cell], isHeading: cell.row < 0, table.alignments[cell.column], isTyping: isTyping)
    }

    func text(_ cell: MarkdownTable.Cell) -> CellText { entry(cell).text }

    /// Narrow columns keep their width, and the wide ones share what is left. None is narrower than its longest word.
    private func shrunk(_ natural: [CGFloat], to available: CGFloat) -> [CGFloat] {
        var widths = natural, open = Set(natural.indices), left = available
        while !open.isEmpty {
            let share = left / CGFloat(open.count), narrow = open.filter { natural[$0] <= share }
            guard !narrow.isEmpty else {
                for c in open {
                    let word = (-1..<table.rows.count).map { texts.longestWord(entry(.init(row: $0, column: c))) }.max() ?? 0
                    widths[c] = max(share.rounded(.down), min(word, 220) + 2 * Self.padding.width)
                }
                break
            }
            for c in narrow { left -= natural[c] }
            open.subtract(narrow)
        }
        return widths
    }

    // MARK: Places

    func frame(_ cell: MarkdownTable.Cell) -> NSRect {
        NSRect(x: columns[cell.column], y: rows[cell.row + 1], width: widths[cell.column], height: heights[cell.row + 1])
    }

    func frame(_ block: TableBlock) -> NSRect { frame(block.from).union(frame(block.to)) }

    /// The nearest cell.
    func cell(at point: NSPoint) -> MarkdownTable.Cell {
        MarkdownTable.Cell(row: (rows.dropFirst().firstIndex { point.y < $0 } ?? rows.count - 1) - 2, column: (columns.dropFirst().firstIndex { point.x < $0 } ?? columns.count - 1) - 1)
    }
}

/// The text of cells and how large it is, kept because typing in one cell leaves the others as they are.
final class CellTexts {
    struct Entry {
        fileprivate let key: Key
        let text: CellText
        /// On one line, unless it has breaks of its own.
        let size: NSSize
    }
    fileprivate struct Key: Hashable { var text: String; var isHeading: Bool; var alignment: MarkdownTable.Alignment?; var isTyping: Bool }
    private struct Fit: Hashable { var key: Key; var width: CGFloat }

    private let styler: Styler
    private var entries: [Key: Entry] = [:]
    private var fits: [Fit: CGFloat] = [:]
    private var words: [Key: CGFloat] = [:]
    private static let most = 20_000

    init(_ styler: Styler) { self.styler = styler }

    /// The text is as it is in the note, or as typed while it is being typed in.
    func entry(_ text: String, isHeading: Bool, _ alignment: MarkdownTable.Alignment?, isTyping: Bool) -> Entry {
        let key = Key(text: text, isHeading: isHeading, alignment: alignment, isTyping: isTyping)
        if let known = entries[key] { return known }
        if entries.count > Self.most { (entries, fits, words) = ([:], [:], [:]) }
        let cell = styler.cell(isTyping ? text : MarkdownTable.typed(text), isHeading: isHeading, alignment, isTyping: isTyping)
        let entry = Entry(key: key, text: cell, size: measure(cell.string, .greatestFiniteMagnitude, isHeading))
        if !isTyping { entries[key] = entry }
        return entry
    }

    func height(of entry: Entry, in width: CGFloat) -> CGFloat {
        let fit = Fit(key: entry.key, width: width)
        if let known = fits[fit] { return known }
        let height = measure(entry.text.string, width, entry.key.isHeading).height
        if !entry.key.isTyping { fits[fit] = height }
        return height
    }

    func longestWord(_ entry: Entry) -> CGFloat {
        if let known = words[entry.key] { return known }
        let string = entry.text.string, ns = string.string as NSString
        var longest: CGFloat = 0, start = 0
        while start < ns.length {
            let gap = ns.rangeOfCharacter(from: .whitespacesAndNewlines, range: NSRange(location: start, length: ns.length - start))
            let end = gap.location == NSNotFound ? ns.length : gap.location
            if end > start { longest = max(longest, string.attributedSubstring(from: NSRange(location: start, length: end - start)).size().width.rounded(.up) + 1) }
            start = max(end, gap.location == NSNotFound ? ns.length : NSMaxRange(gap))
        }
        if !entry.key.isTyping { words[entry.key] = longest }
        return longest
    }

    /// Laid out as a text view would, so that a cell is the same size while it is typed in.
    private func measure(_ string: NSAttributedString, _ width: CGFloat, _ isHeading: Bool) -> NSSize {
        let stack = CellStack(string.length > 0 ? string : styler.cell("x", isHeading: isHeading, nil, isTyping: true).string, width: width)
        var size = stack.size
        if string.length == 0 { size.width = 0 }
        // Room for the caret at the end.
        return NSSize(width: size.width.rounded(.up) + 2, height: size.height.rounded(.up))
    }
}

/// A cell's text laid out by itself, to measure it, draw it, or find what is at a point.
struct CellStack {
    private let storage: NSTextStorage
    private let layout = NSLayoutManager()
    private let container: NSTextContainer

    init(_ string: NSAttributedString, width: CGFloat) {
        storage = NSTextStorage(attributedString: string)
        container = NSTextContainer(size: NSSize(width: min(width, 100_000), height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        layout.ensureLayout(for: container)
    }

    var size: NSSize {
        let used = layout.usedRect(for: container)
        // Text that is centred or on the right starts far along when the width has no end.
        var width: CGFloat = 0
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { _, used, _, _, _ in width = max(width, used.width) }
        return NSSize(width: width, height: max(used.height, layout.extraLineFragmentRect.maxY))
    }

    func draw(at point: NSPoint) {
        let glyphs = layout.glyphRange(for: container)
        layout.drawBackground(forGlyphRange: glyphs, at: point)
        layout.drawGlyphs(forGlyphRange: glyphs, at: point)
    }

    /// The nearest place between two characters, and the character at the point itself, if there is one.
    func hit(_ point: NSPoint) -> (place: Int, character: Int?) {
        guard storage.length > 0 else { return (0, nil) }
        var part: CGFloat = 0
        let n = layout.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: &part)
        let box = layout.boundingRect(forGlyphRange: layout.glyphRange(forCharacterRange: NSRange(location: n, length: 1), actualCharacterRange: nil), in: container)
        let isBreak = (storage.string as NSString).character(at: n) == U.lf
        return (part > 0.5 && !isBreak ? n + 1 : n, box.contains(point) ? n : nil)
    }
}
