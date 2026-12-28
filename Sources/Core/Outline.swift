import Foundation

/// Rearranges a note by its headings. A section is a heading and everything under it.
struct Outline {
    /// One replacement in the text, and the line its heading is on afterwards.
    struct Edit: Equatable { var range: NSRange; var text: String; var line: Int }
    enum Change { case moveUp, moveDown, promote, demote }

    private let units: [UInt16]
    private let lines: [Line]
    /// Headings outside quotes: only these divide a note into sections.
    private let headings: [(line: Int, level: Int)]

    init(_ units: [UInt16]) {
        self.units = units
        lines = BlockParser.parse(units)
        headings = lines.enumerated().compactMap { n, line in
            if case .heading(let level) = line.shape.kind, line.shape.quoteDepth == 0 { (n, level) } else { nil }
        }
    }

    /// Nil if there is nowhere to move to, or a level would go past 1 or 6.
    func edit(_ change: Change, line: Int) -> Edit? {
        guard let i = headings.firstIndex(where: { $0.line == line }) else { return nil }
        switch change {
        case .moveDown:
            let next = end(i)
            guard let j = headings.firstIndex(where: { $0.line == next }), headings[j].level == headings[i].level else { return nil }
            return swap(line, next, end(j), lineAfter: { line + $0 })
        case .moveUp:
            // The nearest section before it at its level, inside the same parent.
            guard let j = headings[..<i].lastIndex(where: { $0.level <= headings[i].level }), headings[j].level == headings[i].level else { return nil }
            return swap(headings[j].line, line, end(i), lineAfter: { _ in headings[j].line })
        case .promote: return shift(i, by: -1)
        case .demote: return shift(i, by: 1)
        }
    }

    /// The line after a section's last.
    private func end(_ i: Int) -> Int {
        headings[(i + 1)...].first { $0.level <= headings[i].level }?.line ?? lines.count
    }

    private func offset(_ line: Int) -> Int { line < lines.count ? lines[line].start : units.count }
    private func text(_ from: Int, _ to: Int) -> String { String(decoding: units[offset(from)..<offset(to)], as: UTF16.self) }

    /// Puts the lines b..<c before a..<b. `lineAfter` is given how many lines went first.
    private func swap(_ a: Int, _ b: Int, _ c: Int, lineAfter: (Int) -> Int) -> Edit {
        let lineBreak = units.firstIndex(of: U.lf).map { $0 > 0 && units[$0 - 1] == U.cr } == true ? "\r\n" : "\n"
        var first = text(b, c), second = text(a, b)
        let isAtEnd = c >= lines.count, endsWithBreak = first.last?.isNewline == true
        if !endsWithBreak { first += lineBreak }
        // A heading reads best with an empty line before it.
        if case let shapes = BlockParser.parse(Array(first.utf16)).dropLast(), shapes.last?.shape.kind != .blank { first += lineBreak }
        if isAtEnd {
            while second.last?.isNewline == true { second.removeLast() }
            if endsWithBreak { second += lineBreak }
        }
        let range = NSRange(location: offset(a), length: offset(c) - offset(a))
        return Edit(range: range, text: first + second, line: lineAfter(BlockParser.parse(Array(first.utf16)).count - 1))
    }

    /// Changes the level of a heading and of those under it.
    private func shift(_ i: Int, by change: Int) -> Edit? {
        let first = headings[i].line, last = end(i)
        let inside = headings.filter { (first..<last).contains($0.line) }
        guard inside.allSatisfy({ (1...6).contains($0.level + change) }) else { return nil }
        var changed = Array(units[offset(first)..<offset(last)])
        for heading in inside.reversed() {
            let at = lines[heading.line].start + lines[heading.line].shape.markerStart - offset(first)
            if change > 0 { changed.insert(U.hash, at: at) } else { changed.remove(at: at) }
        }
        return Edit(range: NSRange(location: offset(first), length: offset(last) - offset(first)), text: String(decoding: changed, as: UTF16.self), line: first)
    }
}
