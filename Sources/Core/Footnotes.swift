import Foundation

/// The footnotes of a note, numbered in the order they are first referred to, whatever they are labelled. Offsets are
/// in UTF-16 units.
struct Footnotes {
    /// [^1]
    struct Reference: Equatable { var label: String, range: Range<Int> }
    /// [^1]: with its text, and any lines indented under it.
    struct Definition: Equatable { var label: String, range: Range<Int>, textFrom: Int, text: String }
    /// ^[written in the sentence]
    struct Inline: Equatable { var range: Range<Int>, textFrom: Int, text: String }

    struct Footnote {
        var number: Int
        /// Nil for one written in the sentence.
        var label: String?
        var references: [Reference] = []
        var definition: Definition?
        var inline: Inline?
        var text: String { definition?.text ?? inline?.text ?? "" }
        /// Nil if it has no text yet.
        var textFrom: Int? { definition?.textFrom ?? inline?.textFrom }
        /// Whether some of the note is in its text, or at the end of it.
        func holds(_ from: Int, _ to: Int) -> Bool { textFrom.map { start in from >= start && to <= start + text.utf16.count } ?? false }
    }

    private(set) var all: [Footnote] = []
    private(set) var references: [Reference] = [], definitions: [Definition] = [], inlines: [Inline] = []
    /// Code, properties and comments, which have none.
    let excluded: [Range<Int>]

    // A label has a limit too, for the same reason as `longest`.
    private static let marker = Pattern(#"^\[\^([^\]\s]{1,200})\]:[ \t]?"#), reference = Pattern(#"\[\^([^\]\s]{1,200})\](?!:)"#), inlineStart = Pattern(#"\^\["#)
    private static let indented = Pattern(#"^(?: {2,}|\t)\S"#), deepIndented = Pattern(#"^(?: {4}|\t)\S"#)

    init(_ text: String) {
        excluded = Self.excluded(text)
        // Almost every note without any is done with here.
        guard text.contains("[^") || text.contains("^[") else { return }
        readDefinitions(text)
        let areas = excluded + definitions.map(\.range)
        func isFree(_ at: Int) -> Bool { !areas.contains { $0.contains(at) } }
        references = Self.reference.all(text).filter { isFree($0.from) }.map { Reference(label: $0[1]!, range: $0.from..<$0.to) }
        var last = 0
        let units = Array(text.utf16)
        for m in Self.inlineStart.all(text) where m.from >= last && isFree(m.from) {
            guard let close = Self.close(units, m.from + 1) else { continue }
            inlines.append(Inline(range: m.from..<close + 1, textFrom: m.to, text: text.cut(m.to..<close)))
            last = close + 1
        }
        number()
    }

    private mutating func readDefinitions(_ text: String) {
        let lines = text.components(separatedBy: "\n"), lengths = lines.map(\.length)
        var starts = [0]
        for length in lengths { starts.append(starts.last! + length + 1) }
        var n = 0
        while n < lines.count {
            defer { n += 1 }
            let start = starts[n]
            guard lines[n].hasPrefix("[^"), !excluded.contains(where: { $0.contains(start) }), let m = Self.marker.first(lines[n]) else { continue }
            var end = start + lengths[n]
            while n + 1 < lines.count {
                if Self.indented.isIn(lines[n + 1]) { end = starts[n + 1] + lengths[n + 1] }
                // A blank line, if the footnote goes on after it.
                else if !(lines[n + 1].trimmed.isEmpty && n + 2 < lines.count && Self.deepIndented.isIn(lines[n + 2])) { break }
                n += 1
            }
            definitions.append(Definition(label: m[1]!, range: start..<end, textFrom: start + m.to, text: text.cut(start + m.to..<end)))
        }
    }

    private mutating func number() {
        let byLabel = Dictionary(definitions.map { ($0.label, $0) }) { first, _ in first }
        var places: [String: Int] = [:]
        let items = (references.map { ($0.range.lowerBound, $0, nil) } + inlines.map { ($0.range.lowerBound, nil, $0) } as [(Int, Reference?, Inline?)]).sorted { $0.0 < $1.0 }
        for (_, reference, inline) in items {
            if let label = reference?.label, let place = places[label] { all[place].references.append(reference!); continue }
            if let label = reference?.label { places[label] = all.count }
            all.append(Footnote(number: all.count + 1, label: reference?.label, references: reference.map { [$0] } ?? [], definition: reference.flatMap { byLabel[$0.label] }, inline: inline))
        }
    }

    /// One in a sentence is no longer than this, so that a note full of ^[ can't hold the app up.
    private static let longest = 6_000

    /// The ] that ends a footnote in the sentence, whose [ is at `open`.
    private static func close(_ units: [UInt16], _ open: Int) -> Int? {
        var depth = 0, i = open
        while i < min(units.count, open + longest) {
            switch units[i] {
            case 92: i += 1 // \
            case U.lf where i + 1 < units.count && units[i + 1] == U.lf: return nil
            case 91: depth += 1
            case 93:
                depth -= 1
                if depth == 0 { return i }
            default: break
            }
            i += 1
        }
        return nil
    }

    // MARK: Where there are none

    private static let front = Pattern(#"^---\r?\n[\s\S]*?\r?\n---(?:\r?\n|$)"#), fence = Pattern(#"^(`{3,}|~{3,})[^\n]*\n[\s\S]*?(?:^\1[ \t]*$|(?![\s\S]))"#, lines: true)
    private static let comment = Pattern(#"%%[\s\S]*?(?:%%|$)"#), code = Pattern(#"(`+)(?!`)[^\n]*?[^`]\1(?!`)"#)

    static func excluded(_ text: String) -> [Range<Int>] {
        var out: [Range<Int>] = []
        if text.hasPrefix("---"), let m = front.first(text) { out.append(m.from..<m.to) }
        if text.contains("```") || text.contains("~~~") { out += fence.all(text).map { $0.from..<$0.to } }
        if text.contains("%%") { out += comment.all(text).map { $0.from..<$0.to } }
        if text.contains("`") { for m in code.all(text) where !out.contains(where: { $0.contains(m.from) }) { out.append(m.from..<m.to) } }
        return out.sorted { $0.lowerBound < $1.lowerBound }
    }
}
