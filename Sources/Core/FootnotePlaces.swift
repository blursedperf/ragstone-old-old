import Foundation

/// Going between a footnote and its number, and what a note's footnotes are known by.
extension Footnotes {
    /// The text of a footnote that holds a place in the note.
    struct Place: Equatable {
        var text: Range<Int>
        /// Just after its first number in the text. Nil if there is none, and for one written in the sentence.
        var reference: Int?
        var isInline: Bool
    }

    func place(at offset: Int) -> Place? {
        if let found = definitions.first(where: { offset >= $0.textFrom && offset <= $0.range.upperBound }) {
            let footnote = all.first { $0.definition?.range == found.range }
            return Place(text: found.textFrom..<found.range.upperBound, reference: footnote?.references.first?.range.upperBound, isInline: false)
        }
        return inlines.first { offset >= $0.textFrom && offset < $0.range.upperBound }.map { Place(text: $0.textFrom..<$0.range.upperBound - 1, reference: nil, isInline: true) }
    }

    /// The footnote whose number is at a place in the text, or if there is none there, the last before it.
    func footnote(near offset: Int) -> Footnote? {
        let found = references.first { offset >= $0.range.lowerBound && offset <= $0.range.upperBound } ?? references.last { $0.range.upperBound <= offset }
        return found.flatMap { found in all.first { $0.label == found.label } }
    }

    private static let stop = Pattern(#"[.?!]["'”’)*]*$"#)

    /// Whether a place is after the last full stop of a footnote, with nothing more in it.
    func isFinished(at offset: Int, in text: String) -> Bool {
        guard let place = place(at: offset), !place.isInline else { return false }
        let before = text.cut(place.text.lowerBound..<offset).trimmed
        return text.cut(offset..<place.text.upperBound).trimmed.isEmpty && before.count > 1 && Self.stop.isIn(before)
    }

    /// Nothing is halfway: every number has its footnote, and every footnote its number.
    var isSettled: Bool {
        let numbered = all.filter { $0.label != nil }, used = Set(numbered.compactMap { $0.definition?.range.lowerBound })
        return !numbered.contains { $0.definition == nil } && definitions.allSatisfy { used.contains($0.range.lowerBound) }
    }

    /// What each footnote is known by, in order, so that it can be found again once others have moved round it.
    var keys: [String] { all.map { $0.label.map { "label:" + $0 } ?? "inline:" + $0.text } }

    /// The note without its footnotes, for a count that leaves them out.
    static func removed(from text: String) -> String {
        let found = Footnotes(text), cuts = (found.references.map(\.range) + found.definitions.map(\.range) + found.inlines.map(\.range)).sorted { $0.lowerBound < $1.lowerBound }
        // A space where each was, so that the words on either side are not joined.
        return TextEdit.apply(cuts.map { TextEdit($0, " ") }, to: text)
    }
}

extension TextEdit {
    init(_ range: Range<Int>, _ text: String) { self.init(range: NSRange(range), text: text) }

    static func apply(_ edits: [TextEdit], to text: String) -> String { String(decoding: apply(edits, to: Array(text.utf16)), as: UTF16.self) }
}
