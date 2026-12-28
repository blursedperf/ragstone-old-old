import Foundation

/// A table in a note: its cells as they are written there, without the pipes between them.
struct MarkdownTable: Equatable {
    enum Alignment { case left, center, right }
    /// Row -1 is the headings.
    struct Cell: Hashable { var row: Int, column: Int }

    var header: [String]
    var alignments: [Alignment?]
    var rows: [[String]]
    /// What comes before each line, such as "> " in a quote.
    var prefix = ""

    /// Larger tables stay as plain text, so that typing in them is quick.
    static let maxCells = 5_000

    /// Nil unless the second line has a dashed part for each heading.
    init?(_ lines: [[UInt16]], prefix: String = "") {
        guard lines.count > 1 else { return nil }
        header = Self.cells(lines[0])
        let marks = Self.cells(lines[1]), width = header.count
        guard marks.count == width, width * (lines.count - 1) <= Self.maxCells, marks.allSatisfy({ $0.contains("-") }) else { return nil }
        alignments = marks.map { mark in
            switch (mark.hasPrefix(":"), mark.hasSuffix(":")) {
            case (true, true): .center
            case (false, true): .right
            case (true, false): .left
            default: nil
            }
        }
        // Rows can be written with too few cells, or too many.
        rows = lines.dropFirst(2).map { line in
            let cells = Self.cells(line)
            return (0..<width).map { cells.indices.contains($0) ? cells[$0] : "" }
        }
        self.prefix = prefix
    }

    /// An empty one.
    init(columns: Int, rows: Int) {
        header = Array(repeating: "", count: columns)
        alignments = Array(repeating: nil, count: columns)
        self.rows = Array(repeating: header, count: rows)
    }

    var last: Cell { Cell(row: rows.count - 1, column: header.count - 1) }

    subscript(cell: Cell) -> String {
        get { cell.row < 0 ? header[cell.column] : rows[cell.row][cell.column] }
        set { if cell.row < 0 { header[cell.column] = newValue } else { rows[cell.row][cell.column] = newValue } }
    }

    /// The nearest cell there is.
    func fitted(_ cell: Cell) -> Cell {
        Cell(row: min(max(cell.row, -1), rows.count - 1), column: min(max(cell.column, 0), header.count - 1))
    }

    // MARK: Reading a line

    /// Where each cell's text is in a line. A pipe after a backslash is part of the text.
    static func ranges(_ line: [UInt16]) -> [Range<Int>] {
        var lo = 0, hi = line.count
        while lo < hi, U.isBlank(line[lo]) { lo += 1 }
        while hi > lo, U.isBlank(line[hi - 1]) { hi -= 1 }
        if lo < hi, line[lo] == U.pipe { lo += 1 }
        var parts: [Range<Int>] = [], start = lo, i = lo
        while i < hi {
            if line[i] == U.backslash, i + 1 < hi, line[i + 1] == U.pipe { i += 2; continue }
            if line[i] == U.pipe {
                parts.append(start..<i)
                start = i + 1
            }
            i += 1
        }
        // The pipe at the end of the line closes the last cell, and does not start another.
        if start < hi || parts.isEmpty { parts.append(start..<hi) }
        return parts.map { part in
            var lo = part.lowerBound, hi = part.upperBound
            while hi > lo, U.isBlank(line[hi - 1]) { hi -= 1 }
            while lo < hi, U.isBlank(line[lo]) { lo += 1 }
            // In an empty cell, after the space that follows the pipe.
            return lo < hi ? lo..<hi : min(part.lowerBound + 1, part.upperBound)..<min(part.lowerBound + 1, part.upperBound)
        }
    }

    private static func cells(_ line: [UInt16]) -> [String] { ranges(line).map { String(decoding: line[$0], as: UTF16.self) } }

    /// The column that a place in a line is in.
    static func column(at place: Int, in line: [UInt16]) -> Int {
        let ranges = ranges(line)
        return ranges.firstIndex { place <= $0.upperBound } ?? ranges.count - 1
    }

    // MARK: Writing it

    /// Past this, a long cell does not push the others along.
    private static let widest = 200

    /// How many places a cell takes in a fixed-width font. Chinese, Japanese and Korean characters take two.
    private static func width(_ text: String) -> Int {
        text.reduce(0) { sum, character in
            guard let c = character.unicodeScalars.first?.value else { return sum }
            let isWide = (0x1100...0x115F).contains(c) || (0x2E80...0xA4CF).contains(c) || (0xAC00...0xD7A3).contains(c) || (0xF900...0xFAFF).contains(c)
                || (0xFE30...0xFE4F).contains(c) || (0xFF00...0xFF60).contains(c) || (0xFFE0...0xFFE6).contains(c) || (0x1F300...0x1FAFF).contains(c)
            return sum + (isWide ? 2 : 1)
        }
    }

    /// Its lines, with the columns lined up.
    var lines: [String] {
        let all = [header] + rows, sizes = all.map { $0.map(Self.width) }
        let widths = header.indices.map { c in min(Self.widest, max(3, sizes.map { $0[c] }.max() ?? 3)) }
        func line(_ n: Int) -> String {
            let cells = all[n].indices.map { c -> String in
                let gap = max(0, widths[c] - sizes[n][c])
                let before = switch alignments[c] { case .right: gap; case .center: gap / 2; default: 0 }
                return String(repeating: " ", count: before) + all[n][c] + String(repeating: " ", count: gap - before)
            }
            return prefix + "| " + cells.joined(separator: " | ") + " |"
        }
        let marks = header.indices.map { c in
            let isLeft = alignments[c] == .left || alignments[c] == .center, isRight = alignments[c] == .right || alignments[c] == .center
            return (isLeft ? ":" : "") + String(repeating: "-", count: widths[c] - (isLeft ? 1 : 0) - (isRight ? 1 : 0)) + (isRight ? ":" : "")
        }
        return [line(0), prefix + "| " + marks.joined(separator: " | ") + " |"] + rows.indices.map { line($0 + 1) }
    }

    /// Where a cell's text starts in its lines, joined with a line break of this length.
    func place(of cell: Cell, lineBreak: Int = 1) -> Int {
        let lines = lines, n = cell.row < 0 ? 0 : cell.row + 2
        let before = lines[..<n].reduce(0) { $0 + $1.utf16.count + lineBreak }, start = prefix.utf16.count
        return before + start + Self.ranges(Array(lines[n].utf16.dropFirst(start)))[cell.column].lowerBound
    }

    // MARK: Typing in a cell

    /// A cell as it is shown for typing in: with real line breaks, and pipes without a backslash.
    static func typed(_ written: String) -> String {
        guard written.contains("<") || written.contains("|") else { return written }
        return written.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: "\\|", with: "|")
    }

    /// The reverse, all on one line.
    static func written(_ typed: String) -> String {
        var text = typed.replacingOccurrences(of: "\r\n", with: "\n")
        for end in ["\r", "\u{2028}", "\u{2029}", "\u{0B}", "\u{0C}", "\u{85}"] { text = text.replacingOccurrences(of: end, with: "\n") }
        return text.replacingOccurrences(of: "\u{A0}", with: " ").trimmingCharacters(in: .init(charactersIn: " \t"))
            .replacingOccurrences(of: "\n", with: "<br>").replacingOccurrences(of: "|", with: "\\|")
    }
}

extension MarkdownTable {
    /// A table and the lines it is on.
    struct Found: Equatable {
        var table: MarkdownTable
        /// The line with the headings.
        var first: Int
        var count: Int
        /// From the start of the headings to the end of the last row, without its line break.
        var range: NSRange
        var lineBreak: String
    }

    static func all(in lines: [Line], _ units: [UInt16]) -> [Found] {
        lines.indices.compactMap { n in
            guard lines[n].shape.kind == .tableDelimiter, n > 0 else { return nil }
            let head = lines[n - 1], depth = head.shape.quoteDepth
            guard lines[n].shape.quoteDepth == depth else { return nil }
            var end = n + 1
            while end < lines.count, lines[end].shape.kind == .tableRow, lines[end].shape.quoteDepth == depth,
                  end + 1 >= lines.count || lines[end + 1].shape.kind != .tableDelimiter { end += 1 }
            let written = lines[(n - 1)..<end].map { Array(units[($0.start + $0.shape.quoteLength)..<($0.start + $0.shape.contentLength)]) }
            let prefix = String(decoding: units[head.start..<(head.start + head.shape.markerStart)], as: UTF16.self)
            guard let table = MarkdownTable(written, prefix: prefix) else { return nil }
            let last = lines[end - 1]
            return Found(table: table, first: n - 1, count: end - n + 1, range: NSRange(location: head.start, length: last.start + last.shape.contentLength - head.start),
                         lineBreak: String(decoding: units[(head.start + head.shape.contentLength)..<lines[n].start], as: UTF16.self))
        }
    }
}
