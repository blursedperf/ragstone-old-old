import Foundation

// A small Markdown parser that works directly on UTF-16 units, so every offset
// it returns can be used as an NSRange without conversion.
//
// It never builds HTML, never follows links, and does a bounded amount of work
// for each line, so a hostile file cannot make the editor hang.

enum LineKind: Equatable {
    case blank, paragraph, rule
    case heading(Int)
    case bullet, ordered
    case task(done: Bool)
    case fence, code
    case tableRow, tableDelimiter
    case frontMatter
}

/// Everything about a line except its position, so that lines can be compared
/// before and after an edit.
struct LineShape: Equatable {
    var length = 0          // including the line break
    var contentLength = 0   // excluding the line break
    var quoteDepth = 0
    var quoteLength = 0     // units taken by the leading "> > "
    var indentLength = 0    // units of white space after the quote prefix
    var indentColumns = 0
    var markerLength = 0    // "## ", "- ", "12. ", "- [ ] "
    var kind = LineKind.blank

    var markerStart: Int { quoteLength + indentLength }
    var bodyStart: Int { markerStart + markerLength }
}

struct Line: Equatable {
    var start: Int
    var shape: LineShape
    var range: NSRange { NSRange(location: start, length: shape.length) }
}

private enum U {
    static let tab: UInt16 = 9, lf: UInt16 = 10, cr: UInt16 = 13, space: UInt16 = 32
    static let bang: UInt16 = 33, hash: UInt16 = 35, lparen: UInt16 = 40, rparen: UInt16 = 41
    static let star: UInt16 = 42, plus: UInt16 = 43, dash: UInt16 = 45, dot: UInt16 = 46
    static let colon: UInt16 = 58, lt: UInt16 = 60, equal: UInt16 = 61, gt: UInt16 = 62
    static let lbracket: UInt16 = 91, backslash: UInt16 = 92, rbracket: UInt16 = 93
    static let caret: UInt16 = 94, underscore: UInt16 = 95, backtick: UInt16 = 96
    static let pipe: UInt16 = 124, tilde: UInt16 = 126, nbsp: UInt16 = 0xA0
    static let paragraphSeparator: UInt16 = 0x2029

    static func isBlank(_ c: UInt16) -> Bool { c == space || c == tab }
    static func isSpace(_ c: UInt16) -> Bool { c == space || c == tab || c == nbsp || c == lf || c == cr }
    static func isDigit(_ c: UInt16) -> Bool { c >= 48 && c <= 57 }
    static func isPunctuation(_ c: UInt16) -> Bool {
        (33...47).contains(c) || (58...64).contains(c) || (91...96).contains(c) || (123...126).contains(c)
    }
    static func isWord(_ c: UInt16) -> Bool { !isSpace(c) && !isPunctuation(c) }
}

// MARK: - Blocks

enum BlockParser {
    private struct Fence { var char: UInt16; var count: Int; var depth: Int }

    static func parse(_ u: [UInt16]) -> [Line] {
        var lines: [Line] = []
        lines.reserveCapacity(u.count / 40 + 1)
        var fence: Fence?
        var inFrontMatter = false
        var inTable = false
        var i = 0
        let n = u.count

        while i < n {
            var end = i
            while end < n, u[end] != U.lf, u[end] != U.cr, u[end] != U.paragraphSeparator { end += 1 }
            var next = end
            if next < n { next += (u[next] == U.cr && next + 1 < n && u[next + 1] == U.lf) ? 2 : 1 }

            var s = LineShape()
            s.length = next - i
            s.contentLength = end - i

            if lines.isEmpty, isFrontMatterMark(u, i, end), closesFrontMatter(u, next) {
                inFrontMatter = true
                s.kind = .frontMatter
            } else if inFrontMatter {
                s.kind = .frontMatter
                if isFrontMatterMark(u, i, end) { inFrontMatter = false }
            } else {
                classify(u, i, end, &s, &fence)
                // A table begins at its delimiter row, which also claims the line above it.
                if s.kind == .paragraph || s.kind == .bullet, isTableDelimiter(u, i + s.quoteLength, end),
                   let above = lines.last, above.shape.kind == .paragraph,
                   u[above.start..<(above.start + above.shape.contentLength)].contains(U.pipe) {
                    lines[lines.count - 1].shape.kind = .tableRow
                    s.kind = .tableDelimiter
                    s.markerLength = 0
                    inTable = true
                } else if inTable, s.kind == .paragraph, u[i..<end].contains(U.pipe) {
                    s.kind = .tableRow
                } else {
                    inTable = false
                }
            }
            lines.append(Line(start: i, shape: s))
            i = next
        }
        // The empty last line, after a final line break or in an empty document.
        if n == 0 || [U.lf, U.cr, U.paragraphSeparator].contains(u[n - 1]) {
            lines.append(Line(start: n, shape: LineShape()))
        }
        return lines
    }

    private static func isFrontMatterMark(_ u: [UInt16], _ lo: Int, _ hi: Int) -> Bool {
        hi - lo == 3 && u[lo] == U.dash && u[lo + 1] == U.dash && u[lo + 2] == U.dash
    }

    /// Front matter only counts if it is closed within the first 200 lines.
    private static func closesFrontMatter(_ u: [UInt16], _ from: Int) -> Bool {
        var i = from
        for _ in 0..<200 where i < u.count {
            var end = i
            while end < u.count, u[end] != U.lf, u[end] != U.cr { end += 1 }
            if isFrontMatterMark(u, i, end) { return true }
            i = end + 1
            if end < u.count, u[end] == U.cr, i < u.count, u[i] == U.lf { i += 1 }
        }
        return false
    }

    private static func classify(_ u: [UInt16], _ lo: Int, _ hi: Int, _ s: inout LineShape, _ fence: inout Fence?) {
        var p = lo
        // Quote prefix. Inside a fence, take no more levels than the fence has.
        let maxDepth = fence.map(\.depth) ?? 16
        while s.quoteDepth < maxDepth {
            var q = p
            while q < hi, q - p < 3, u[q] == U.space { q += 1 }
            guard q < hi, u[q] == U.gt else { break }
            q += 1
            if q < hi, u[q] == U.space { q += 1 }
            p = q
            s.quoteDepth += 1
        }
        s.quoteLength = p - lo
        if let open = fence, s.quoteDepth < open.depth { fence = nil }

        let afterQuote = p
        while p < hi, U.isBlank(u[p]) {
            s.indentColumns += u[p] == U.tab ? 4 : 1
            p += 1
        }

        if let open = fence {
            s.kind = .code
            let run = runLength(u, p, hi, open.char)
            if run >= open.count, u[(p + run)..<hi].allSatisfy(U.isBlank) {
                s.kind = .fence
                fence = nil
            }
            s.indentColumns = 0
            return
        }
        s.indentLength = p - afterQuote
        guard p < hi else { s.kind = .blank; return }

        let c = u[p]
        if c == U.backtick || c == U.tilde {
            let run = runLength(u, p, hi, c)
            if run >= 3, c == U.tilde || !u[(p + run)..<hi].contains(U.backtick) {
                s.kind = .fence
                fence = Fence(char: c, count: run, depth: s.quoteDepth)
                return
            }
        }
        if c == U.hash {
            let run = runLength(u, p, hi, c)
            if run <= 6, p + run == hi || U.isBlank(u[p + run]) {
                var q = p + run
                while q < hi, U.isBlank(u[q]) { q += 1 }
                s.kind = .heading(run)
                s.markerLength = q - p
                return
            }
        }
        if c == U.dash || c == U.star || c == U.underscore, isRule(u, p, hi, c) {
            s.kind = .rule
            return
        }
        if c == U.dash || c == U.star || c == U.plus, p + 1 < hi, U.isBlank(u[p + 1]) {
            s.kind = .bullet
            s.markerLength = 2
            if p + 5 < hi, u[p + 2] == U.lbracket, u[p + 4] == U.rbracket, U.isBlank(u[p + 5]) {
                let mark = u[p + 3]
                if mark == U.space || mark == 120 || mark == 88 {
                    s.kind = .task(done: mark != U.space)
                    s.markerLength = 6
                }
            }
            return
        }
        if U.isDigit(c) {
            var q = p
            while q < hi, q - p < 9, U.isDigit(u[q]) { q += 1 }
            if q + 1 < hi, u[q] == U.dot || u[q] == U.rparen, U.isBlank(u[q + 1]) {
                s.kind = .ordered
                s.markerLength = q + 2 - p
                return
            }
        }
        s.kind = .paragraph
    }

    private static func runLength(_ u: [UInt16], _ p: Int, _ hi: Int, _ c: UInt16) -> Int {
        var q = p
        while q < hi, u[q] == c { q += 1 }
        return q - p
    }

    private static func isRule(_ u: [UInt16], _ p: Int, _ hi: Int, _ c: UInt16) -> Bool {
        var count = 0
        for q in p..<hi {
            if u[q] == c { count += 1 } else if !U.isBlank(u[q]) { return false }
        }
        return count >= 3
    }

    private static func isTableDelimiter(_ u: [UInt16], _ lo: Int, _ hi: Int) -> Bool {
        var pipes = 0, dashes = 0
        for q in lo..<hi {
            switch u[q] {
            case U.pipe: pipes += 1
            case U.dash: dashes += 1
            case U.colon, U.space, U.tab: break
            default: return false
            }
        }
        return pipes > 0 && dashes > 0
    }
}

// MARK: - Inline

struct InlineStyle: OptionSet, Hashable {
    let rawValue: UInt16
    static let bold = InlineStyle(rawValue: 1)
    static let italic = InlineStyle(rawValue: 2)
    static let code = InlineStyle(rawValue: 4)
    static let strike = InlineStyle(rawValue: 8)
    static let highlight = InlineStyle(rawValue: 16)
    static let link = InlineStyle(rawValue: 32)
    static let image = InlineStyle(rawValue: 64)
    /// Markdown punctuation, hidden unless the caret is on the line.
    static let syntax = InlineStyle(rawValue: 128)
}

struct InlineParser {
    static let maxLength = 10_000
    private static let maxDepth = 8

    private let u: [UInt16]
    private var out: [InlineStyle]
    private var budget = 200_000

    /// One style for each UTF-16 unit of `text`.
    static func styles(for text: [UInt16]) -> [InlineStyle] {
        var parser = InlineParser(text)
        if text.count <= maxLength { parser.parse(0, text.count, 0) }
        return parser.out
    }

    private init(_ text: [UInt16]) {
        u = text
        out = Array(repeating: [], count: text.count)
    }

    private mutating func mark(_ lo: Int, _ hi: Int, _ style: InlineStyle) {
        for i in lo..<hi { out[i].formUnion(style) }
    }

    /// Counts work done. Once the budget is gone, searches fail and text stays plain.
    private mutating func spend() -> Bool {
        budget -= 1
        return budget > 0
    }

    private mutating func parse(_ lo: Int, _ hi: Int, _ depth: Int) {
        guard depth < Self.maxDepth else { return }
        var i = lo
        while i < hi {
            let c = u[i]
            switch c {
            case U.backslash where i + 1 < hi && U.isPunctuation(u[i + 1]):
                mark(i, i + 1, .syntax)
                i += 2
            case U.backtick:
                let n = run(i, hi)
                if let close = closingBackticks(i + n, hi, n) {
                    mark(i, i + n, .syntax)
                    mark(i + n, close, .code)
                    mark(close, close + n, .syntax)
                    i = close + n
                } else { i += n }
            case U.star, U.underscore:
                i = emphasis(i, lo, hi, depth)
            case U.tilde, U.equal:
                let n = run(i, hi)
                if n == 2, i + 2 < hi, !U.isSpace(u[i + 2]), let close = closingPair(i + 2, hi, c) {
                    mark(i, i + 2, .syntax)
                    mark(i + 2, close, c == U.tilde ? .strike : .highlight)
                    mark(close, close + 2, .syntax)
                    parse(i + 2, close, depth + 1)
                    i = close + 2
                } else { i += n }
            case U.bang where i + 1 < hi && u[i + 1] == U.lbracket:
                i = link(i + 1, hi, depth, imageMark: i) ?? i + 1
            case U.lbracket:
                i = link(i, hi, depth, imageMark: nil) ?? i + 1
            case U.lt:
                i = autolink(i, hi) ?? i + 1
            case 104 where i == lo || !U.isWord(u[i - 1]): // h
                i = bareURL(i, hi) ?? i + 1
            default:
                i += 1
            }
        }
    }

    private func run(_ i: Int, _ hi: Int) -> Int {
        var j = i
        while j < hi, u[j] == u[i] { j += 1 }
        return j - i
    }

    private mutating func closingBackticks(_ from: Int, _ hi: Int, _ n: Int) -> Int? {
        var j = from
        while j < hi {
            guard spend() else { return nil }
            if u[j] == U.backtick {
                let m = run(j, hi)
                if m == n { return j }
                j += m
            } else { j += 1 }
        }
        return nil
    }

    private mutating func closingPair(_ from: Int, _ hi: Int, _ c: UInt16) -> Int? {
        var j = from
        while j + 1 < hi {
            guard spend() else { return nil }
            if u[j] == U.backslash { j += 2; continue }
            if u[j] == c, u[j + 1] == c, j > from, !U.isSpace(u[j - 1]) { return j }
            j += 1
        }
        return nil
    }

    /// Returns where parsing should continue.
    private mutating func emphasis(_ i: Int, _ lo: Int, _ hi: Int, _ depth: Int) -> Int {
        let c = u[i], n = run(i, hi), start = i + n
        guard n <= 3, start < hi, !U.isSpace(u[start]),
              c == U.star || i == lo || !U.isWord(u[i - 1]) else { return start }
        var innerOpen = false
        var j = start
        while j < hi {
            guard spend() else { return start }
            if u[j] == U.backslash { j += 2; continue }
            if u[j] == U.backtick {
                let m = run(j, hi)
                j = closingBackticks(j + m, hi, m).map { $0 + m } ?? j + m
                continue
            }
            guard u[j] == c else { j += 1; continue }
            let m = run(j, hi)
            let canClose = !U.isSpace(u[j - 1]) && (c == U.star || j + m == hi || !U.isWord(u[j + m]))
            if canClose, m == n || (m == 3 && n < 3 && innerOpen) {
                let close = j + m - n
                mark(i, start, .syntax)
                mark(start, close, n == 1 ? .italic : n == 2 ? .bold : [.bold, .italic])
                mark(close, close + n, .syntax)
                parse(start, close, depth + 1)
                return close + n
            }
            if m == 3 - n { innerOpen.toggle() }
            j += m
        }
        return start
    }

    private mutating func closingBracket(_ from: Int, _ hi: Int, _ open: UInt16, _ close: UInt16) -> Int? {
        var level = 1
        var j = from
        while j < hi {
            guard spend() else { return nil }
            if u[j] == U.backslash { j += 2; continue }
            if u[j] == open { level += 1 }
            if u[j] == close {
                level -= 1
                if level == 0 { return j }
            }
            j += 1
        }
        return nil
    }

    private mutating func link(_ i: Int, _ hi: Int, _ depth: Int, imageMark: Int?) -> Int? {
        guard let close = closingBracket(i + 1, hi, U.lbracket, U.rbracket) else { return nil }
        let first = imageMark ?? i
        let style: InlineStyle = imageMark == nil ? .link : .image

        // [[Note]] and [[Note|label]]
        if i + 1 < close, u[i + 1] == U.lbracket, u[close - 1] == U.rbracket, close - i > 3 {
            var labelStart = i + 2
            if let bar = u[labelStart..<(close - 1)].firstIndex(of: U.pipe), bar + 1 < close - 1 { labelStart = bar + 1 }
            mark(first, labelStart, .syntax)
            mark(labelStart, close - 1, style)
            mark(close - 1, close + 1, .syntax)
            return close + 1
        }
        // [^footnote]
        if i + 1 < close, u[i + 1] == U.caret {
            mark(i, close + 1, .link)
            return close + 1
        }
        // [text](target) and [text][reference]
        guard close + 1 < hi, close > i + 1 else { return nil }
        let end: Int?
        switch u[close + 1] {
        case U.lparen: end = closingBracket(close + 2, hi, U.lparen, U.rparen)
        case U.lbracket: end = closingBracket(close + 2, hi, U.lbracket, U.rbracket)
        default: end = nil
        }
        guard let end else { return nil }
        mark(first, i + 1, .syntax)
        mark(i + 1, close, style)
        mark(close, end + 1, .syntax)
        parse(i + 1, close, depth + 1)
        return end + 1
    }

    private func startsWithURL(_ i: Int, _ hi: Int) -> Bool {
        ["http://", "https://"].contains { u[i..<hi].starts(with: $0.utf16) }
    }

    private mutating func autolink(_ i: Int, _ hi: Int) -> Int? {
        guard i + 1 < hi, startsWithURL(i + 1, hi) || u[(i + 1)..<hi].starts(with: "mailto:".utf16),
              let close = u[i..<hi].firstIndex(of: U.gt), !u[i..<close].contains(where: U.isSpace) else { return nil }
        mark(i, i + 1, .syntax)
        mark(i + 1, close, .link)
        mark(close, close + 1, .syntax)
        return close + 1
    }

    private mutating func bareURL(_ i: Int, _ hi: Int) -> Int? {
        guard startsWithURL(i, hi) else { return nil }
        var end = i
        while end < hi, !U.isSpace(u[end]), u[end] != U.gt, u[end] != U.rparen { end += 1 }
        while end > i, [U.dot, 44, U.colon, 59, U.star, U.bang, 63].contains(u[end - 1]) { end -= 1 }
        mark(i, end, .link)
        return end
    }
}

// MARK: - Comparing two parses

enum LineDiff {
    /// The number of lines that are unchanged at the start and at the end.
    static func common(_ a: [Line], _ b: [Line]) -> (prefix: Int, suffix: Int) {
        let limit = min(a.count, b.count)
        var prefix = 0
        while prefix < limit, a[prefix].shape == b[prefix].shape { prefix += 1 }
        var suffix = 0
        while suffix < limit - prefix, a[a.count - 1 - suffix].shape == b[b.count - 1 - suffix].shape { suffix += 1 }
        return (prefix, suffix)
    }

    /// The index of the line that contains `location`.
    static func index(of location: Int, in lines: [Line]) -> Int {
        var lo = 0, hi = lines.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if lines[mid].start <= location { lo = mid } else { hi = mid - 1 }
        }
        return max(lo, 0)
    }
}
