import Foundation

/// What a footnote cites, and what is wrong with it. Offsets are in the footnote.
struct CiteFootnote {
    struct Citation {
        var segment: CiteSegment
        /// Nil if it reads as a sentence and not as a citation.
        var match: CiteSource.Match?
        var issues: [CiteIssue]
        var kind: CiteSource.Kind? { match?.source.kind }
    }

    var citations: [Citation]
    var issues: [CiteIssue]
    /// Those that say something.
    var sources: [Citation] { citations.filter { !$0.segment.body.isEmpty } }

    private static let closingItalics = Pattern("[*_]+$")

    init(_ text: String, showsInfo: Bool = true, isBeingTyped: Bool = false) {
        citations = CiteSegment.split(text).map { Self.read($0, showsInfo) }
        issues = citations.flatMap(\.issues) + Self.between(citations, text)
        let trimmed = CiteSegment.trimmingEnd(text), end = trimmed.length
        if end > 0, !isBeingTyped, !CiteSegment.isClosed(Self.closingItalics.removing(from: trimmed)) {
            issues.append(CiteIssue("closing-stop", .error, end - 1..<end, "Footnotes end with a full stop.", "r 1.1.4", fix: .init(range: end..<end, text: ".")))
        }
    }

    // MARK: One citation

    private static let signalFixes = [
        (Pattern(#"^See,?\s(?:e\.g\.|eg\.?|for example),?\s"#, ignoringCase: true), "See, eg, "), (Pattern(#"^(?:E\.g\.|e\.g\.),?\s"#), "See, eg, "),
        (Pattern(#"^Cf\.\s"#, ignoringCase: true), "Cf "), (Pattern(#"^Compare\swith\s"#, ignoringCase: true), "Compare "),
    ]
    private static let italicSignal = Pattern(#"^[*_]((?:See|Cf|Compare|Contra|But see)[^*_]*)[*_]\s"#)
    /// What may follow a citation: ", which …", " — …" and so on.
    private static let comment = Pattern(#"^(?:,\s(?=[a-z])|\s[—–]\s|:\s|\s\((?:emphasis|citations?|footnotes?|alterations?)\s[a-z ]+\))"#)
    private static let hintSource = Pattern(#"\s*\(AGLC4[^)]*\)$"#)

    private static func isAllRead(_ match: CiteSource.Match, _ body: String) -> Bool {
        match.length == body.length || comment.isIn(body.cut(match.length..<body.length))
    }

    /// The kind of source it goes furthest as.
    private static func best(_ body: String, hasSignal: Bool) -> CiteSource.Match {
        var best: (match: CiteSource.Match, score: Int)?
        for source in CiteSource.all {
            let match = source.match(body, hasSignal: hasSignal), reach = match.length * 100 + match.found.count
            let score = match.isComplete && isAllRead(match, body) ? 4_000_000 + match.length : match.isClaimed ? 2_000_000 + reach : reach
            if score > best?.score ?? -1 { best = (match, score) }
        }
        return best!.match
    }

    private static func read(_ segment: CiteSegment, _ showsInfo: Bool) -> Citation {
        var issues: [CiteIssue] = []
        for (pattern, right) in signalFixes {
            guard let m = pattern.first(segment.text), m.text != right else { continue }
            issues.append(CiteIssue("signal-form", .error, segment.from..<segment.from + CiteSegment.trimmingEnd(m.text).length, "Write the signal as “\(right.trimmed)”.", "r 1.2",
                                    fix: .init(range: segment.from..<segment.from + m.to, text: right)))
        }
        if let m = italicSignal.first(segment.text) {
            issues.append(CiteIssue("signal-italics", .error, segment.from..<segment.from + m.to - 1, "Introductory signals are not italicised.", "r 1.2",
                                    fix: .init(range: segment.from..<segment.from + m.to, text: m[1]! + " ")))
        }
        guard !segment.body.isEmpty else { return Citation(segment: segment, match: nil, issues: issues) }

        let match = best(segment.body, hasSignal: segment.signal != nil), source = match.source, isAllRead = isAllRead(match, segment.body)
        let name = source.label.lowercased(), start = segment.bodyFrom, end = start + segment.body.length
        /// What it still needs, or else what it could have.
        let missing = source.elements.dropFirst(match.next).first { !$0.isOptional } ?? source.elements.dropFirst(match.next).first
        guard match.isClaimed || (match.isComplete && isAllRead && match.found.count >= 2) else {
            // It reads as a sentence. One that looks like the start of a citation is only mentioned.
            if segment.isFinished, showsInfo, match.found.count >= 2, source.kind != .subsequent {
                issues.append(CiteIssue("possibly-incomplete", .info, start..<start + match.length, "Possibly an incomplete \(name) citation\(missing.map { ": expected \($0.label.lowercased()) next" } ?? "").", source.ref))
            }
            return Citation(segment: segment, match: nil, issues: issues)
        }
        issues += match.issues.map { $0.moved(by: start) }
        if segment.isFinished, !match.isComplete {
            let hasMore = match.length < segment.body.length
            let to = hasMore ? end : start + match.length, from = start + (hasMore ? match.length : max(0, match.found.last?.from ?? match.length))
            issues.append(CiteIssue("incomplete", .error, min(from, to - 1)..<to, "Incomplete \(name) citation: missing \(missing.map { "\($0.label.lowercased()) — \($0.hint)" } ?? "element").", source.ref))
        } else if segment.isFinished, !isAllRead {
            let last = source.elements.first { $0.id == match.found.last?.id }?.label.lowercased() ?? "citation"
            let next = source.elements.indices.contains(match.next) ? source.elements[match.next] : nil
            let advice = next.map { ": expected \($0.label.lowercased()) or the end of the citation. \($0.label): \(hintSource.removing(from: $0.hint))." } ?? ": the citation should end here."
            issues.append(CiteIssue("unexpected", .warning, start + match.length..<end, "Unexpected text after the \(last) of this \(name) citation\(advice)", source.ref))
        }
        return Citation(segment: segment, match: match, issues: issues)
    }

    // MARK: One citation after another

    private static let reportOnly = Pattern(#"^\d+\s[A-Z][A-Za-z ]*\s\d+$"#), colonEnd = Pattern(#":\s*$"#), small = Pattern("^[a-z]")
    private static let actOrder = ["Cth", "ACT", "NSW", "NT", "Qld", "SA", "Tas", "Vic", "WA"]

    private static func between(_ citations: [Citation], _ text: String) -> [CiteIssue] {
        var out: [CiteIssue] = [], hasCase = false
        for (n, citation) in citations.enumerated() {
            let segment = citation.segment, whole = segment.from..<segment.to
            defer { hasCase = hasCase || citation.kind?.isCase == true }
            if let signal = segment.signal {
                let upper = signal.prefix(1).uppercased() + signal.dropFirst(), end = segment.from + signal.length
                if segment.separator == ";" {
                    let semicolon = (text as NSString).range(of: ";", options: .backwards, range: NSRange(location: 0, length: segment.from)).location
                    out.append(CiteIssue("signal-new-sentence", .error, semicolon..<end, "A source with a different introductory signal starts a new sentence, not after a semicolon.", "r 1.1.3", fix: .init(range: semicolon..<end, text: ". " + upper)))
                } else if small.isIn(signal), segment.separator == "." || !colonEnd.isIn(text.cut(0..<segment.from)) {
                    out.append(CiteIssue("signal-case", .error, segment.from..<end, "An introductory signal starting a sentence is capitalised.", "r 1.2", fix: .init(range: segment.from..<segment.from + 1, text: String(upper.prefix(1)))))
                }
            }
            guard n > 0 else { continue }
            // "(1999) 198 CLR 180; 164 ALR 606; [1999] HCA 36" (r 2.2.7). A report with no year is not read as a case.
            let isNameless = citation.kind?.isCase == true && citation.match?.text("name") == nil
            if segment.separator == ";", hasCase, isNameless || (citation.kind == nil && reportOnly.isIn(segment.body)) {
                out.append(CiteIssue("parallel-citation", .error, whole, "Do not give parallel citations: cite only the most authoritative report.", "r 2.2.7"))
            }
            // The Commonwealth's Act comes first, then the others by the alphabet (r 3.3).
            if let a = place(citations[n - 1]), let b = place(citation), b < a {
                out.append(CiteIssue("leg-order", .warning, whole, "Cite parallel Acts with the Commonwealth first, then the states and territories in alphabetical order.", "r 3.3"))
            }
        }
        return out
    }

    private static func place(_ citation: Citation) -> Int? {
        guard citation.kind == .legislation, let found = citation.match?.text("jurisdiction") else { return nil }
        return actOrder.firstIndex(of: String(found.text.trimmed.dropFirst().dropLast()))
    }
}
