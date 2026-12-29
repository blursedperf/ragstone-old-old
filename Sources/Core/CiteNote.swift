import Foundation

/// Everything in a note's footnotes that is not as the AGLC has it, with offsets in the note.
struct CiteNote {
    struct Options {
        /// Rules that are turned off.
        var off: Set<String> = []
        var showsInfo = true
        /// The footnote it is in is still being typed, and need not be finished.
        var caret: Int?
    }

    /// A footnote longer than this is not read as citations, so that no note can hold the app up.
    private static let longest = 6_000

    let footnotes: Footnotes
    /// In the order of the footnotes. Nil for one with no text.
    let read: [CiteFootnote?]
    private(set) var issues: [CiteIssue] = []

    init(_ text: String, _ options: Options = Options()) {
        footnotes = Footnotes(text)
        var found: [CiteIssue] = []
        read = footnotes.all.map { note in
            guard let from = note.textFrom, note.text.length <= Self.longest else { return nil }
            let end = from + CiteSegment.trimmingEnd(note.text).length, isBeingTyped = options.caret.map { $0 >= from && $0 <= end } ?? false
            let citations = CiteFootnote(note.text, showsInfo: options.showsInfo, isBeingTyped: isBeingTyped)
            let style = Self.withoutSpans(CiteStyle.check(note.text, without: options.off), citations.issues)
            found += (Self.withoutExplained(note.text, citations.issues, style, isBeingTyped) + style).map { $0.moved(by: from) }
            return citations
        }
        found += markers(text) + CiteLinks(footnotes, read).issues
        var seen: Set<String> = []
        issues = found.filter { issue in
            guard !options.off.contains(issue.rule), options.showsInfo || issue.severity != .info else { return false }
            return seen.insert(issue.fix.map { "\(issue.range) \($0.range) \($0.text)" } ?? "\(issue.rule) \(issue.range)").inserted
        }.enumerated().sorted { ($0.element.range.lowerBound, $0.element.range.upperBound, $0.offset) < ($1.element.range.lowerBound, $1.element.range.upperBound, $1.offset) }
            .map { Self.widened($0.element, text as NSString) }
    }

    // MARK: Two that say the same

    private static let spanRules: Set = ["en-dash", "span-digits"], notSpans: Set = ["cch-reference", "start-page-span"], explainable: Set = ["unexpected", "incomplete", "possibly-incomplete"]

    /// Without those about spans where the citation says that the numbers are not one, such as ¶81-161.
    private static func withoutSpans(_ style: [CiteIssue], _ citations: [CiteIssue]) -> [CiteIssue] {
        let owned = citations.filter { notSpans.contains($0.rule) }.map(\.range)
        return style.filter { s in !spanRules.contains(s.rule) || !owned.contains { s.range.lowerBound >= $0.lowerBound - 1 && s.range.upperBound <= $0.upperBound + 1 } }
    }

    /// Without those that the style's own fixes would settle: in "175 CLR 1 at 45", with the "at" put right, the 45 is
    /// a pinpoint like any other.
    private static func withoutExplained(_ text: String, _ issues: [CiteIssue], _ style: [CiteIssue], _ isBeingTyped: Bool) -> [CiteIssue] {
        issues.filter { issue in
            guard explainable.contains(issue.rule) else { return true }
            let from = issue.range.lowerBound, to = issue.range.upperBound
            if issue.rule == "unexpected", style.contains(where: { $0.range.lowerBound <= from + 1 && $0.range.upperBound >= to }) { return false }
            let causes = style.filter { $0.fix != nil && $0.range.upperBound >= from - 1 && $0.range.lowerBound <= to + 2 }
            guard !causes.isEmpty else { return true }
            return CiteFootnote(CiteIssue.fixing(text, causes).text, showsInfo: issue.rule == "possibly-incomplete", isBeingTyped: isBeingTyped).issues.contains { $0.rule == issue.rule }
        }
    }

    // MARK: Footnote numbers in the text

    private static let quoteAfter = Pattern(#"^['’"”](?=[\s.,;:!?)]|$)"#)

    private func markers(_ text: String) -> [CiteIssue] {
        let units = text as NSString
        var out: [CiteIssue] = []
        for range in footnotes.references.map(\.range) + footnotes.inlines.map(\.range) {
            let from = range.lowerBound, to = range.upperBound, after = units.substring(with: NSRange(location: to, length: min(2, units.length - to)))
            let isQuote = Self.quoteAfter.isIn(after)
            if isQuote || after.first.map({ ".,;:!?".contains($0) }) == true {
                let name = isQuote ? "closing quotation marks" : "punctuation"
                out.append(CiteIssue("ref-after-punct", .error, from..<to + 1, "Footnote numbers go after \(name).", "r 1.1.2",
                                     fix: .init(range: from..<to + 1, text: units.substring(with: NSRange(location: to, length: 1)) + text.cut(range), label: isQuote ? "Move after quotation mark" : "Move after punctuation")))
            }
            var space = from
            while space > 0, [U.space, U.tab].contains(units.character(at: space - 1)) { space -= 1 }
            if space < from, space > 0, units.character(at: space - 1) != U.lf {
                out.append(CiteIssue("ref-space", .warning, space..<to, "No space before a footnote number.", "r 1.1.2", fix: .init(range: space..<from, text: "")))
            }
        }
        for note in footnotes.all {
            if let label = note.label, note.definition == nil { out.append(CiteIssue("ref-undefined", .error, note.references[0].range, "Footnote [^\(label)] has no text.")) }
            for extra in note.references.dropFirst() {
                out.append(CiteIssue("ref-reused", .warning, extra.range, "Footnote \(note.number) is referenced more than once. Each reference needs its own footnote; cite again with “Ibid” or “(n \(note.number))”.", "r 1.4"))
            }
        }
        let used = Set(footnotes.all.compactMap { $0.definition?.range })
        for note in footnotes.definitions where !used.contains(note.range) {
            out.append(CiteIssue("def-unused", .warning, note.range.lowerBound..<note.textFrom, "Footnote [^\(note.label)] is never referenced in the text."))
        }
        return out
    }

    // MARK: Showing them

    private static let visible = Pattern(#"[\p{L}\p{N}]"#), isSpace = Pattern(#"^\s"#)

    /// One that covers only punctuation is widened to the word before it, so that it can be seen and pointed at.
    private static func widened(_ issue: CiteIssue, _ text: NSString) -> CiteIssue {
        guard !visible.isIn((text as String).cut(issue.range)) else { return issue }
        func isSpace(_ i: Int) -> Bool { Self.isSpace.match(text, at: i) != nil || UnicodeScalar(text.character(at: i)).map(CharacterSet.whitespacesAndNewlines.contains) == true }
        let marks: Set<UInt16> = [U.space, U.tab, U.star, 95]
        var from = issue.range.lowerBound, to = issue.range.upperBound, out = issue
        while from > 0, marks.contains(text.character(at: from - 1)) { from -= 1 }
        while from > 0, !isSpace(from - 1) { from -= 1 }
        // All of "(n 1)," and not just "1),".
        let word = (text as String).cut(from..<issue.range.lowerBound)
        if word.contains(")"), !word.contains("(") {
            let open = text.range(of: "(", options: .backwards, range: NSRange(location: 0, length: from)).location
            if open != NSNotFound, from - open <= 30, !(text as String).cut(open..<from).contains("\n") { from = open }
        }
        if from == issue.range.lowerBound {
            while to < text.length, marks.contains(text.character(at: to)) { to += 1 }
            while to < text.length, !isSpace(to) { to += 1 }
        }
        out.range = from..<to
        return out
    }
}

extension CiteNote {
    /// The text with everything put right that can be. One fix can show the need for another, so it looks again a few times.
    static func fixingAll(_ text: String, without off: Set<String>) -> (text: String, count: Int) {
        var text = text, count = 0
        for _ in 0..<4 {
            let (new, number) = CiteIssue.fixing(text, CiteNote(text, Options(off: off, showsInfo: false)).issues)
            guard number > 0, new != text else { break }
            (text, count) = (new, count + number)
        }
        return (text, count)
    }
}
