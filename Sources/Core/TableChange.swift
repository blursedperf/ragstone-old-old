import Foundation

/// A block of cells, from one corner to the other.
struct TableBlock: Equatable {
    /// Where it was started, and where it was taken to.
    var from, to: MarkdownTable.Cell

    init(_ from: MarkdownTable.Cell, _ to: MarkdownTable.Cell? = nil) { (self.from, self.to) = (from, to ?? from) }

    var rows: ClosedRange<Int> { min(from.row, to.row)...max(from.row, to.row) }
    var columns: ClosedRange<Int> { min(from.column, to.column)...max(from.column, to.column) }
    var first: MarkdownTable.Cell { .init(row: rows.lowerBound, column: columns.lowerBound) }
    var isOne: Bool { from == to }

    func contains(_ cell: MarkdownTable.Cell) -> Bool { rows.contains(cell.row) && columns.contains(cell.column) }
}

/// Something to do to the rows or columns of a table. The numbers are the tags of the commands for them.
enum TableChange: Int, CaseIterable {
    case rowBelow, rowAbove, columnRight, columnLeft
    case duplicateRow, moveRowUp, moveRowDown, moveColumnLeft, moveColumnRight
    case alignLeft, alignCenter, alignRight, alignPlain
    case sortUp, sortDown
    case deleteRow, deleteColumn, deleteTable
}

extension MarkdownTable {
    var whole: TableBlock { TableBlock(Cell(row: -1, column: 0), last) }

    /// The table afterwards, and the cell to go to. Nil if there is nothing to do. Deleting all of it is not done here.
    func changed(_ change: TableChange, _ block: TableBlock) -> (table: MarkdownTable, cell: Cell)? {
        var t = self, cell = block.to
        let rows = block.rows, columns = block.columns
        switch change {
        case .rowBelow, .rowAbove:
            let at = max(0, change == .rowBelow ? rows.upperBound + 1 : rows.lowerBound)
            t.rows.insert(header.map { _ in "" }, at: at)
            cell.row = at
        case .columnRight, .columnLeft:
            let at = change == .columnRight ? columns.upperBound + 1 : columns.lowerBound
            t.insertColumn(at: at)
            cell.column = at
        case .duplicateRow:
            let from = max(0, rows.lowerBound)
            guard from <= rows.upperBound else { return nil }
            t.rows.insert(contentsOf: self.rows[from...rows.upperBound], at: rows.upperBound + 1)
            cell.row += rows.upperBound - from + 1
        case .moveRowUp:
            guard rows.lowerBound > 0 else { return nil }
            return (moved(row: rows.lowerBound - 1, to: rows.upperBound), Cell(row: cell.row - 1, column: cell.column))
        case .moveRowDown:
            guard rows.lowerBound >= 0, rows.upperBound < last.row else { return nil }
            return (moved(row: rows.upperBound + 1, to: rows.lowerBound), Cell(row: cell.row + 1, column: cell.column))
        case .moveColumnLeft:
            guard columns.lowerBound > 0 else { return nil }
            return (moved(column: columns.lowerBound - 1, to: columns.upperBound), Cell(row: cell.row, column: cell.column - 1))
        case .moveColumnRight:
            guard columns.upperBound < last.column else { return nil }
            return (moved(column: columns.upperBound + 1, to: columns.lowerBound), Cell(row: cell.row, column: cell.column + 1))
        case .alignLeft: for c in columns { t.alignments[c] = .left }
        case .alignCenter: for c in columns { t.alignments[c] = .center }
        case .alignRight: for c in columns { t.alignments[c] = .right }
        case .alignPlain: for c in columns { t.alignments[c] = nil }
        case .sortUp, .sortDown: t.sort(by: columns.lowerBound, up: change == .sortUp)
        case .deleteRow:
            let from = max(0, rows.lowerBound)
            guard from <= rows.upperBound else { return nil }
            t.rows.removeSubrange(from...rows.upperBound)
            cell.row = from
        case .deleteColumn:
            guard columns.count < header.count else { return nil }
            t.header.removeSubrange(columns)
            t.alignments.removeSubrange(columns)
            for r in t.rows.indices { t.rows[r].removeSubrange(columns) }
            cell.column = columns.lowerBound
        case .deleteTable: return nil
        }
        return t == self ? nil : (t, t.fitted(cell))
    }

    private mutating func insertColumn(at n: Int) {
        header.insert("", at: n)
        alignments.insert(nil, at: n)
        for r in rows.indices { rows[r].insert("", at: n) }
    }

    /// `to` is its number once it has moved.
    func moved(row: Int, to: Int) -> MarkdownTable {
        var t = self
        t.rows.insert(t.rows.remove(at: row), at: to)
        return t
    }

    func moved(column: Int, to: Int) -> MarkdownTable {
        var t = self
        t.header.insert(t.header.remove(at: column), at: to)
        t.alignments.insert(t.alignments.remove(at: column), at: to)
        for r in t.rows.indices { t.rows[r].insert(t.rows[r].remove(at: column), at: to) }
        return t
    }

    /// By what is shown, with numbers in order of size and empty cells last.
    private mutating func sort(by column: Int, up: Bool) {
        let keys = rows.map { row -> String in
            let text = Array(Self.typed(row[column]).utf16), styles = InlineParser.styles(for: text)
            return String(decoding: text.indices.filter { !styles[$0].contains(.syntax) }.map { text[$0] }, as: UTF16.self)
        }
        rows = rows.indices.sorted { a, b in
            if keys[a].isEmpty != keys[b].isEmpty { return keys[b].isEmpty }
            let order = keys[a].localizedStandardCompare(keys[b])
            return order == .orderedSame ? a < b : (order == .orderedAscending) == up
        }.map { rows[$0] }
    }

    // MARK: Copying, pasting and clearing

    /// The cells of a block with tabs between them, as spreadsheets take them.
    func text(of block: TableBlock) -> String {
        block.rows.map { r in
            block.columns.map { self[Cell(row: r, column: $0)].replacingOccurrences(of: "\\|", with: "|") }.joined(separator: "\t")
        }.joined(separator: "\n")
    }

    /// Cells from a spreadsheet or another table. Nil for other text.
    static func cells(pasted text: String) -> [[String]]? {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").trimmingCharacters(in: .newlines).components(separatedBy: "\n")
        if text.contains("\t") { return lines.map { $0.components(separatedBy: "\t").map(written) } }
        let units = Array(lines.joined(separator: "\n").utf16), found = all(in: BlockParser.parse(units), units)
        guard found.count == 1, found[0].count == lines.count else { return nil }
        return [found[0].table.header] + found[0].table.rows
    }

    /// Writes cells in from the first of a block, adding rows and columns as needed. One cell fills all of the block.
    /// Also returns the block now filled, or nil if the table would be too large.
    func filled(_ block: TableBlock, with cells: [[String]]) -> (table: MarkdownTable, block: TableBlock)? {
        guard let width = cells.map(\.count).max(), width > 0 else { return nil }
        let isOne = cells.count == 1 && width == 1, start = block.first
        let end = isOne ? Cell(row: block.rows.upperBound, column: block.columns.upperBound) : Cell(row: start.row + cells.count - 1, column: start.column + width - 1)
        guard (max(end.column, last.column) + 1) * (max(end.row, last.row) + 2) <= Self.maxCells else { return nil }
        var t = self
        while t.last.column < end.column { t.insertColumn(at: t.header.count) }
        while t.last.row < end.row { t.rows.append(t.header.map { _ in "" }) }
        for r in start.row...end.row {
            for c in start.column...end.column {
                let line = isOne ? cells[0] : cells[r - start.row], n = isOne ? 0 : c - start.column
                if line.indices.contains(n) { t[Cell(row: r, column: c)] = line[n] }
            }
        }
        return (t, TableBlock(start, end))
    }
}
