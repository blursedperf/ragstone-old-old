import Foundation

struct InlineStyle: OptionSet, Hashable {
    let rawValue: UInt16
    static let bold = InlineStyle(rawValue: 1)
    static let italic = InlineStyle(rawValue: 2)
    static let code = InlineStyle(rawValue: 4)
    static let strike = InlineStyle(rawValue: 8)
    static let highlight = InlineStyle(rawValue: 16)
    static let link = InlineStyle(rawValue: 32)
    static let image = InlineStyle(rawValue: 64)
    /// Markdown punctuation, hidden unless the caret is beside what it marks.
    static let syntax = InlineStyle(rawValue: 128)
}

struct InlineParser {
    static let maxLength = 10_000
    private static let maxDepth = 8

    private let u: [UInt16]
    private var out: [InlineStyle]
    private var links: [Link] = []
    private var marks: [Mark] = []
    private var budget = 200_000

    /// Punctuation, and all of what it marks, itself included: a bold word, or a link.
    struct Mark: Equatable { var range: Range<Int>, of: Range<Int> }

    /// A link to a file, [[Note]] or [label](Note.md), or an embed, which has "!" before it.
    struct Link: Equatable {
        /// All of it, brackets included.
        var range: Range<Int>
        /// Empty for a link to a heading in the same note.
        var name: String
        var heading: String?
        /// The units the name is written in.
        var nameRange: Range<Int>
        var isEmbed = false
        /// Written as in a web address, with %20 for a space.
        var isEncoded = false

        var note: NoteLink { NoteLink(name: name, heading: heading) }
    }

    /// One style for each UTF-16 unit of `text`, and the links and punctuation in it.
    static func parse(_ text: [UInt16]) -> (styles: [InlineStyle], links: [Link], marks: [Mark]) {
        var parser = InlineParser(text)
        if text.count <= maxLength { parser.parse(0, text.count, 0) }
        return (parser.out, parser.links, parser.marks)
    }

    static func styles(for text: [UInt16]) -> [InlineStyle] { parse(text).styles }

    private init(_ text: [UInt16]) {
        u = text
        out = Array(repeating: [], count: text.count)
    }

    private mutating func mark(_ lo: Int, _ hi: Int, _ style: InlineStyle) {
        for i in lo..<hi { out[i].formUnion(style) }
    }

    /// Marks lo..<hi as the punctuation of `whole`.
    private mutating func syntax(_ lo: Int, _ hi: Int, of whole: Range<Int>) {
        mark(lo, hi, .syntax)
        marks.append(Mark(range: lo..<hi, of: whole))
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
                syntax(i, i + 1, of: i..<(i + 2))
                i += 2
            case U.backtick:
                let n = run(i, hi)
                if let close = closingBackticks(i + n, hi, n) {
                    syntax(i, i + n, of: i..<(close + n))
                    mark(i + n, close, .code)
                    syntax(close, close + n, of: i..<(close + n))
                    i = close + n
                } else { i += n }
            case U.star, U.underscore:
                i = emphasis(i, lo, hi, depth)
            case U.tilde, U.equal:
                let n = run(i, hi)
                if n == 2, i + 2 < hi, !U.isSpace(u[i + 2]), let close = closingPair(i + 2, hi, c) {
                    syntax(i, i + 2, of: i..<(close + 2))
                    mark(i + 2, close, c == U.tilde ? .strike : .highlight)
                    syntax(close, close + 2, of: i..<(close + 2))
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
                syntax(i, start, of: i..<(close + n))
                mark(start, close, n == 1 ? .italic : n == 2 ? .bold : [.bold, .italic])
                syntax(close, close + n, of: i..<(close + n))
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
            let bar = u[labelStart..<(close - 1)].firstIndex(of: U.pipe)
            // In a table the bar has a backslash before it, which is not part of the name.
            let nameEnd = bar.map { $0 > labelStart && u[$0 - 1] == U.backslash ? $0 - 1 : $0 } ?? close - 1
            addLink(first..<(close + 1), named: labelStart..<nameEnd, isEmbed: imageMark != nil)
            if let bar, bar + 1 < close - 1 { labelStart = bar + 1 }
            syntax(first, labelStart, of: first..<(close + 1))
            mark(labelStart, close - 1, style)
            syntax(close - 1, close + 1, of: first..<(close + 1))
            return close + 1
        }
        // [^footnote]
        if i + 1 < close, u[i + 1] == U.caret {
            mark(i, close + 1, .link)
            return close + 1
        }
        // [text](target) and [text][reference]
        guard close + 1 < hi else { return nil }
        let end: Int?
        switch u[close + 1] {
        case U.lparen: end = closingBracket(close + 2, hi, U.lparen, U.rparen)
        case U.lbracket: end = closingBracket(close + 2, hi, U.lbracket, U.rbracket)
        default: end = nil
        }
        guard let end else { return nil }
        // Added after any link inside the text, so that links are in the order of their names.
        // One with no text only counts if it is an embed.
        let isAddress = u[close + 1] == U.lparen && (imageMark != nil || close > i + 1)
        defer { if isAddress { addAddress(first..<(end + 1), written: (close + 2)..<end, isEmbed: imageMark != nil) } }
        guard close > i + 1 else { return nil }
        syntax(first, i + 1, of: first..<(end + 1))
        mark(i + 1, close, style)
        syntax(close, end + 1, of: first..<(end + 1))
        parse(i + 1, close, depth + 1)
        return end + 1
    }

    private mutating func addLink(_ range: Range<Int>, named: Range<Int>, isEmbed: Bool) {
        var name = named.lowerBound..<(u[named].firstIndex(of: U.hash) ?? named.upperBound)
        while let c = u[name].first, U.isBlank(c) { name = (name.lowerBound + 1)..<name.upperBound }
        while let c = u[name].last, U.isBlank(c) { name = name.lowerBound..<(name.upperBound - 1) }
        links.append(Link(range: range, name: String(decoding: u[name], as: UTF16.self),
                          heading: NoteLink(String(decoding: u[named], as: UTF16.self)).heading, nameRange: name, isEmbed: isEmbed))
    }

    /// The address in [label](address "title"), if it is for a file and not the web.
    private mutating func addAddress(_ range: Range<Int>, written: Range<Int>, isEmbed: Bool) {
        var name = written
        while let c = u[name].last, U.isBlank(c) { name = name.lowerBound..<(name.upperBound - 1) }
        while let c = u[name].first, U.isBlank(c) { name = (name.lowerBound + 1)..<name.upperBound }
        if u[name].last == U.quote, let title = name.dropLast().last(where: { u[$0] == U.quote && $0 > name.lowerBound && u[$0 - 1] == U.space }) {
            name = name.lowerBound..<(title - 1)
        }
        if u[name].first == U.lt, u[name].last == U.gt, name.count > 2 { name = (name.lowerBound + 1)..<(name.upperBound - 1) }
        var heading: String?
        if let hash = u[name].firstIndex(of: U.hash) {
            if hash + 1 < name.upperBound { heading = decoded((hash + 1)..<name.upperBound) }
            name = name.lowerBound..<hash
        }
        let text = decoded(name)
        guard text.isEmpty ? heading != nil && !isEmbed : isEmbed ? !text.contains("://") : NoteLink.canLead(to: text) else { return }
        links.append(Link(range: range, name: text, heading: heading, nameRange: name, isEmbed: isEmbed, isEncoded: true))
    }

    /// Reads %20 as a space, and so on.
    private func decoded(_ range: Range<Int>) -> String {
        let text = String(decoding: u[range], as: UTF16.self)
        return text.removingPercentEncoding ?? text
    }

    private func startsWithURL(_ i: Int, _ hi: Int) -> Bool {
        ["http://", "https://"].contains { u[i..<hi].starts(with: $0.utf16) }
    }

    private mutating func autolink(_ i: Int, _ hi: Int) -> Int? {
        guard i + 1 < hi, startsWithURL(i + 1, hi) || u[(i + 1)..<hi].starts(with: "mailto:".utf16),
              let close = u[i..<hi].firstIndex(of: U.gt), !u[i..<close].contains(where: U.isSpace) else { return nil }
        syntax(i, i + 1, of: i..<(close + 1))
        mark(i + 1, close, .link)
        syntax(close, close + 1, of: i..<(close + 1))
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
