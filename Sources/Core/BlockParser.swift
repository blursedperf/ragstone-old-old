import Foundation

/// Decides what each line is: a heading, a list item, code, and so on.
enum BlockParser {
    private struct Fence { var char: UInt16; var count: Int; var depth: Int }

    static func parse(_ u: [UInt16]) -> [Line] {
        var lines: [Line] = []
        lines.reserveCapacity(u.count / 40 + 1)
        var fence: Fence?
        var inFrontMatter = false
        var inTable = false
        var callout: Callout?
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
                // A callout is the whole of a quote that starts with its mark.
                if s.quoteDepth == 0 { callout = nil } else {
                    if lines.last?.shape.quoteDepth ?? 0 == 0, s.kind == .paragraph, let found = Callout.parse(u, i + s.markerStart, end) { (callout, s.calloutLength) = found }
                    s.callout = callout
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
            findBox(u, p + 2, hi, &s)
            return
        }
        if U.isDigit(c) {
            var q = p
            while q < hi, q - p < 9, U.isDigit(u[q]) { q += 1 }
            if q + 1 < hi, u[q] == U.dot || u[q] == U.rparen, U.isBlank(u[q + 1]) {
                s.kind = .ordered
                s.markerLength = q + 2 - p
                findBox(u, q + 2, hi, &s)
                return
            }
        }
        s.kind = .paragraph
    }

    /// Makes a list item a task if a box such as "[ ] " comes next.
    private static func findBox(_ u: [UInt16], _ p: Int, _ hi: Int, _ s: inout LineShape) {
        guard p + 3 < hi, u[p] == U.lbracket, u[p + 2] == U.rbracket, U.isBlank(u[p + 3]), let state = TaskState(u[p + 1]) else { return }
        s.kind = .task(state)
        s.markerLength += 4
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
