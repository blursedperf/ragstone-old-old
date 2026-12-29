import Foundation

/// How a note's footnotes refer to each other: "Ibid", "(n 3)", and sources that are cited in full again (r 1.4).
struct CiteLinks {
    typealias Citation = CiteFootnote.Citation
    private(set) var issues: [CiteIssue] = []
    private let notes: [Footnotes.Footnote], read: [CiteFootnote?]

    init(_ footnotes: Footnotes, _ read: [CiteFootnote?]) {
        (notes, self.read) = (footnotes.all, read)
        /// The footnote that each source was first cited in.
        var first: [String: Int] = [:]
        for (n, footnote) in read.enumerated() {
            guard let footnote, let base = notes[n].textFrom else { continue }
            for (place, citation) in footnote.citations.enumerated() {
                let whole = base + citation.segment.bodyFrom..<base + citation.segment.to, isFirst = place == 0
                if citation.kind == .ibid { checkIbid(citation, n, isFirst, base, whole) }
                if citation.kind == .subsequent { checkReference(citation, n, isFirst, base, whole) }
                guard let key = Self.key(citation) else { continue }
                guard let earlier = first[key] else { first[key] = n; continue }
                if earlier == n - 1, isFirst, canBeIbid(citation, n) {
                    issues.append(useIbid("Same source as the preceding footnote: use “Ibid”.", citation, whole))
                } else if earlier != n {
                    let short = Self.shortReference(citation, earlier + 1)
                    issues.append(CiteIssue("repeat-citation", .warning, whole, "Already cited in full in footnote \(earlier + 1): use a short reference\(short.map { " such as “\($0.filter { $0 != "*" && $0 != "_" })”" } ?? " with “(n X)”").", "r 1.4.1",
                                            fix: short.map { .init(range: whole, text: $0, label: "Use short reference") }))
                }
            }
        }
    }

    // MARK: Ibid

    private mutating func checkIbid(_ citation: Citation, _ n: Int, _ isFirst: Bool, _ base: Int, _ whole: Range<Int>) {
        func flag(_ rule: String, _ severity: CiteIssue.Severity, _ message: String) { issues.append(CiteIssue(rule, severity, whole, message, "r 1.4.3")) }
        let before = n > 0 ? read[n - 1] : nil
        if isFirst, before != nil, let found = citation.match?.text("pinpoint"), let last = pinpoint(n - 1), Self.pinpoints(citation).joined(separator: ", ") == last {
            let range = base + citation.segment.bodyFrom + found.from..<base + citation.segment.bodyFrom + found.to
            issues.append(CiteIssue("ibid-same-pinpoint", .warning, range, "The pinpoint is the same as in the preceding footnote: write “Ibid” alone.", "r 1.4.3", fix: .init(range: range, text: "")))
        }
        if n == 0 { return flag("ibid-first", .error, "“Ibid” refers to the preceding footnote, but this is the first footnote.") }
        if !isFirst { return flag("ibid-position", .warning, "“Ibid” refers to the preceding footnote: it is normally the first source in a footnote.") }
        guard let before else { return }
        // Only a warning, because it may be a kind of source that isn't known here.
        if before.citations.allSatisfy({ $0.kind == nil }) { return flag("ibid-no-source", .warning, "“Ibid” refers to the source in the preceding footnote, which does not look like a citation.") }
        if before.sources.count != 1 { flag("ibid-multiple", .error, "“Ibid” cannot be used when the preceding footnote cites more than one source. Use a short reference with “(n X)”.") }
    }

    /// The pinpoint that a footnote comes to, looking back past any "Ibid" with none of its own.
    private func pinpoint(_ n: Int) -> String? {
        for i in (0...n).reversed() {
            guard let sources = read[i]?.sources, sources.count == 1 else { return nil }
            let pins = Self.pinpoints(sources[0])
            if !pins.isEmpty { return pins.joined(separator: ", ") }
            if sources[0].kind != .ibid { return nil }
        }
        return nil
    }

    /// Whether the footnote before cites one source only. "Ibid" alone would take its pinpoint too, so one with none
    /// can't follow one that has one.
    private func canBeIbid(_ citation: Citation, _ n: Int) -> Bool {
        guard n > 0, let sources = read[n - 1]?.sources, sources.count == 1 else { return false }
        return !Self.pinpoints(citation).isEmpty || Self.pinpoints(sources[0]).isEmpty
    }

    private func useIbid(_ message: String, _ citation: Citation, _ whole: Range<Int>) -> CiteIssue {
        let text = ([citation.segment.signal == nil ? "Ibid" : "ibid"] + [Self.pinpoints(citation).joined(separator: ", ")].filter { !$0.isEmpty }).joined(separator: " ")
        return CiteIssue("use-ibid", .warning, whole, message, "r 1.4.3", fix: .init(range: whole, text: text, label: "Replace with Ibid"))
    }

    // MARK: (n 3)

    private static let number = Pattern(#"\d+"#)

    private mutating func checkReference(_ citation: Citation, _ n: Int, _ isFirst: Bool, _ base: Int, _ whole: Range<Int>) {
        guard let found = citation.match?.text("n"), let target = Self.number.first(found.text).flatMap({ Int($0.text) }) else { return }
        let start = base + citation.segment.bodyFrom, range = start + found.from + 1..<start + found.to
        func flag(_ rule: String, _ severity: CiteIssue.Severity, _ message: String) { issues.append(CiteIssue(rule, severity, range, message, "r 1.4.1")) }
        if target > notes.count { return flag("n-missing", .error, "There is no footnote \(target).") }
        if target > n || target < 1 { return flag("n-forward", .error, "“(n \(target))” must refer to an earlier footnote.") }
        if let short = Self.text(citation, "short") {
            let words = Self.plain(short).split(separator: " ").filter { $0.count > 2 }, text = Self.plain(notes[target - 1].text)
            if !words.isEmpty, !words.contains(where: { text.contains($0) }) { flag("n-mismatch", .warning, "Footnote \(target) does not seem to cite “\(short.filter { $0 != "*" && $0 != "_" })”.") }
        }
        if target == n, isFirst, canBeIbid(citation, n) { issues.append(useIbid("The source is the only one in the preceding footnote: use “Ibid”.", citation, whole)) }
    }

    // MARK: Which source it is

    private static let marks = Pattern("[*_'‘’\"“”]"), spaces = Pattern(#"\s+"#), lead = Pattern(#"^[,\s]+"#), brackets = Pattern(#"^\(|\)$"#), and = Pattern(#"\sand\s"#), between = Pattern(#",\s|\sand\s"#), etAl = Pattern(#"\bet al\b"#)
    private static func plain(_ text: String) -> String { spaces.replacing(marks.removing(from: text)) { _ in " " }.trimmed.lowercased() }
    private static func text(_ citation: Citation, _ id: String) -> String? { citation.match?.text(id).map { lead.removing(from: $0.text) } }
    static func pinpoints(_ citation: Citation) -> [String] {
        citation.match?.found.filter { $0.id == "pinpoint" || $0.id == "pinpoint-more" }.map { lead.removing(from: $0.text) } ?? []
    }

    /// The same for two full citations of one source.
    private static func key(_ citation: Citation) -> String? {
        switch citation.kind {
        case .caseNeutral, .caseReported, .caseUnreported: text(citation, "name").map { "case:" + plain($0) }
        case .treaty: text(citation, "title").map { "treaty:" + plain($0) }
        case .journal, .chapter, .book, .newspaper, .internet: text(citation, "title").map { "src:\(plain(text(citation, "author") ?? ""))|\(plain($0))" }
        default: nil
        }
    }

    /// How a source is cited again (r 1.4.1): "*Mabo* (n 3) 30", "Smith (n 3)".
    static func shortReference(_ citation: Citation, _ number: Int) -> String? {
        let end = (["(n \(number))"] + [pinpoints(citation).joined(separator: ", ")].filter { !$0.isEmpty }).joined(separator: " ")
        let short = text(citation, "short").map { brackets.removing(from: $0) }
        if citation.kind?.isCase == true || citation.kind == .treaty {
            guard let title = short.map({ $0.filter { !"'‘’".contains($0) } }) ?? text(citation, citation.kind == .treaty ? "title" : "name") else { return nil }
            return "*\(CiteParts.plain(title))* \(end)"
        }
        guard let author = text(citation, "author") else { return short.map { "\($0) \(end)" } }
        func surname(_ name: String) -> String { spaces.split(name.trimmed).last ?? name }
        let first = surname(between.split(author)[0])
        if etAl.isIn(author) { return "\(first) et al \(end)" }
        return between.isIn(author) ? "\(first) and \(surname(and.split(author).last!)) \(end)" : "\(first) \(end)"
    }
}
