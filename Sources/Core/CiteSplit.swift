import Foundation

/// One citation in a footnote. Offsets are in the footnote.
struct CiteSegment: Equatable {
    /// Without the "; " before it or the last full stop.
    var from: Int, to: Int, text: String
    /// "See", "Cf" and so on.
    var signal: String?
    /// Where what follows the signal starts.
    var bodyFrom: Int, body: String
    /// What is between it and the one before: ";" or, for a new sentence, ".".
    var separator: Character?
    /// False only for the last one, until the footnote has its full stop.
    var isFinished: Bool

    private static let ending = Pattern(#"[.?!](?:['’"”])?$"#), endSpace = Pattern(#"\s+$"#), lead = Pattern(#"^\s*"#)
    /// Forms that the AGLC does not use are read as signals too, so that what follows them is still checked.
    private static let signals = Pattern("^(?:" + CiteData.signals.map(Pattern.plain).joined(separator: "|") + #"|Eg,|Cf\.)\s"#, ignoringCase: true)
    private static let quotes = Pattern(#"(^|[\s(])['‘“"](.+?)['’”"](?=[\s,.;:)?!]|$)"#), link = Pattern("<https?:")
    private static let nextSentence = Pattern(#"\.\s+(?:[*_]?[A-Z‘'(])"#)
    /// A full stop after one of these does not end a sentence.
    private static let abbreviation = Pattern(#"(?:^|\s)(?:[A-Z]|Pty|Co|Inc|No|Nos|Dr|Mr|Mrs|Ms|Prof|Jr|Sr|St|vol|Vol|ch|pt|ed|eds|v|cf|Cf|eg|Eg|ie|al|e\.g|i\.e|op cit|loc cit)$"#)

    static func trimmingEnd(_ text: String) -> String { endSpace.removing(from: text) }
    /// Whether a footnote ends with a full stop, or a quotation that does.
    static func isClosed(_ text: String) -> Bool { ending.isIn(text) }

    /// Split where there is a semicolon or a new sentence outside brackets, quotations, italics and links.
    static func split(_ text: String) -> [CiteSegment] {
        let trimmed = trimmingEnd(text), closing = ending.first(trimmed)
        let body = closing?.text.length == 1 ? String(trimmed.dropLast()) : trimmed
        let whole = body as NSString, units = Array(body.utf16)
        let quoted = quotes.all(body).map { $0.from + $0[1]!.length..<$0.to }
        var parts: [(from: Int, to: Int, separator: Character?)] = [], start = 0, separator: Character?
        var depth = 0, isLink = false, italic: UInt16?
        func at(_ i: Int) -> UInt16? { units.indices.contains(i) ? units[i] : nil }
        func endsSentence(_ i: Int) -> Bool {
            nextSentence.match(whole, at: i) != nil && !abbreviation.isIn(whole.substring(to: i)) && !quoted.contains { i > $0.lowerBound && i < $0.upperBound }
        }
        for (i, c) in units.enumerated() {
            switch c {
            case 60 where link.match(whole, at: i) != nil: isLink = true // <
            case 62 where isLink: isLink = false // >
            case _ where isLink: break
            case U.star, 95: if at(i + 1) != c, at(i - 1) != c { italic = italic == c ? nil : italic ?? c }
            case U.lparen, 91: depth += 1
            case U.rparen, 93: depth = max(0, depth - 1)
            case 59 where depth == 0 && italic == nil, U.dot where depth == 0 && italic == nil && endsSentence(i):
                parts.append((start, i, separator))
                (start, separator) = (i + 1, c == 59 ? ";" : ".")
            default: break
            }
        }
        parts.append((start, units.count, separator))
        return parts.enumerated().map { n, part in
            let raw = body.cut(part.from..<part.to), from = part.from + (lead.first(raw)?.text.length ?? 0), text = body.cut(from..<part.to)
            let signal = signals.first(text), bodyFrom = from + (signal?.text.length ?? 0)
            return CiteSegment(from: from, to: part.to, text: text, signal: signal.map { trimmingEnd($0.text) }, bodyFrom: bodyFrom, body: body.cut(bodyFrom..<part.to),
                               separator: part.separator, isFinished: n < parts.count - 1 || closing != nil)
        }
    }
}
