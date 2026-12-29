import Foundation

/// A kind of source, and the elements of a full citation of it in order.
struct CiteSource {
    enum Kind: String {
        case legislation, legislationShort = "legislation-short", explanatory
        case caseNeutral = "case-mnc", caseReported = "case-reported", caseUnreported = "case-unreported"
        case hansard, treaty, journal, chapter, book, newspaper, internet, paper, submission, ibid, subsequent

        var isCase: Bool { self == .caseNeutral || self == .caseReported || self == .caseUnreported }
    }

    var kind: Kind, label: String, ref: String
    /// Once this element is found, the text is held to be of this kind and is checked as one.
    var claimedBy: String
    var example: String, start: String
    var elements: [CiteElement]
}

/// Acts, Bills and what explains them (ch 3).
extension CiteSource {
    private typealias P = CiteParts
    private static let looseYear = Pattern(#"^\*[^*]+\*\s\d{4}$"#), lastYear = Pattern(#"\s\d{4}$"#), bill = Pattern(#"\bBill(?:\s\(No\s\d+\))?\s\d{4}[*_]?$"#), and = Pattern(#"\s(and|or)\s(?=[\d(])"#)

    static let legislation = CiteSource(kind: .legislation, label: "Legislation", ref: "ch 3", claimedBy: "jurisdiction", example: "*Native Title Act 1993* (Cth) s 223", start: "*${Title Year}* (${Cth})", elements: [
        CiteElement("title", "Title and year", "Short title including the year, in italics (AGLC4 r 3.1.1)", "*${Title Year}*",
                    #"(?:\*[^*\n]+?\s\d{4}\*|_[^_\n]+?\s\d{4}_|\*[^*\n]+\*\s\d{4}|[A-Z][A-Za-z0-9 ,'’()&-]*?\s\d{4}(?=\s?\((?:\#(P.jurisdiction)|[A-Z][A-Za-z.' ]*)\)))"#) { m, _ in checkActTitle(m) },
        CiteElement("jurisdiction", "Jurisdiction", "Abbreviated, in round brackets: (Cth), (NSW), (Vic) … (AGLC4 r 3.1.3)", " (${Cth})", #"\s?\([A-Z][A-Za-z.' ]*\)"#) { m, _ in checkJurisdiction(m) },
        CiteElement("pinpoint", "Pinpoint", "Section, part, schedule …: s 5, ss 5–7, pt 2, sch 1 (AGLC4 r 3.1.4)", " s ${1}", #"\s\#(P.actPin)"#, optional: true) { m, _ in checkAnd(m) },
        CiteElement("definition", "Definition", "(definition of 'term'), after the section containing it (AGLC4 r 3.1.6)", " (definition of '${term}')",
                    #"\s\(definition of \#(P.openQuote)[^'’\n]+\#(P.closeQuote)(?:\spara\s(?:\([^()]+\))+)?\)"#, optional: true),
        CiteElement("pinpoint-more", "Further pinpoint", "Another designator, eg “, sch 2”", ", ${s 1}", #",\s\#(P.actPin)"#, optional: true, repeats: true) { m, _ in checkAnd(m) },
        P.shortTitle,
    ])

    private static func checkActTitle(_ m: CiteFound) -> [CiteIssue] {
        if looseYear.isIn(m.text) {
            return [m.flag("leg-year-italics", .error, "The year is part of the title and is italicised.", "r 3.1.2", put: "*\(P.plain(lastYear.removing(from: m.text))) \(m.text.suffix(4))*")]
        }
        // A Bill is cited as an Act is, but not in italics (r 3.2).
        if bill.isIn(m.text.trimmed) {
            return m.isItalic ? [m.flag("bill-italics", .error, "The title and year of a Bill are not italicised.", "r 3.2", put: P.plain(m.text))] : []
        }
        return m.isItalic ? [] : [m.flag("leg-italics", .error, "Titles of legislation are italicised.", "r 3.1.1", put: "*\(m.text.trimmed)*")]
    }

    private static func checkJurisdiction(_ m: CiteFound) -> [CiteIssue] {
        var out: [CiteIssue] = []
        let name = String(m.text.trimmed.dropFirst().dropLast())
        if m.text.hasPrefix("(") {
            out.append(m.flag("leg-jurisdiction-space", .warning, "Put a space before the jurisdiction.", "r 3.1.3", put: " ", over: m.from..<m.from))
        }
        if let fixed = CiteData.jurisdictionFixes[name] {
            out.append(m.flag("leg-jurisdiction", .error, "Abbreviate the jurisdiction as “\(fixed)”.", "r 3.1.3", at: m.body..<m.to, put: fixed, over: m.body + 1..<m.to - 1))
        } else if !CiteData.jurisdictions.contains(name) {
            out.append(m.flag("leg-jurisdiction-unknown", .warning, "“\(name)” is not a recognised AGLC4 jurisdiction abbreviation.", "r 3.1.3", at: m.body..<m.to))
        }
        return out
    }

    /// "ss 5, 7 and 9" has a comma before the last too (r 3.1.5).
    private static func checkAnd(_ m: CiteFound) -> [CiteIssue] {
        guard let x = and.first(m.text) else { return [] }
        return [m.flag("leg-and", .warning, "Separate pinpoints with commas, not “and”.", "r 3.1.5", at: m.from + x.from + 1..<m.from + x.to - 1, put: ", ", over: m.from + x.from..<m.from + x.to)]
    }

    /// The Constitution, and two treaties that are cited by title alone (r 8.8).
    private static let titleAlone = Pattern(#"^[*_](?:(?:Australian |Commonwealth )?Constitution|Charter of the United Nations|Statute of the International Court of Justice)[*_]$"#)

    static let legislationShort = CiteSource(kind: .legislationShort, label: "Legislation (short title)", ref: "r 3.5", claimedBy: "pinpoint", example: "*Native Title Act* s 223", start: "*${Short Title}* s ${1}", elements: [
        CiteElement("title", "Short title", "The Australian Constitution, or the short title defined when the Act was first cited", "*${Short Title}*", P.italic) { m, _ in
            titleAlone.isIn(m.text) ? [] : [m.flag("leg-short-n", .error, "A later reference to legislation by its short title needs the footnote of the full citation: “*Short Title* (n X) s 5”.", "r 3.5")]
        },
        CiteElement("pinpoint", "Pinpoint", "s 5, pt 2, sch 1", " s ${1}", #"\s\#(P.actPin)"#),
        CiteElement("pinpoint-more", "Further pinpoint", "Another designator, eg “, sch 2”", ", ${s 1}", #",\s\#(P.actPin)"#, optional: true, repeats: true),
    ])

    static let explanatory = CiteSource(kind: .explanatory, label: "Explanatory memorandum", ref: "ch 3", claimedBy: "bill", example: "Explanatory Memorandum, Online Safety Bill 2021 (Cth) 12 [45]", start: "Explanatory Memorandum, ${Bill Title Year} (${Cth})", elements: [
        CiteElement("type", "Document", "Explanatory Memorandum, Revised Explanatory Memorandum, Explanatory Statement …", "Explanatory Memorandum",
                    #"(?:(?:Revised|Supplementary|Replacement|Correction to the)\s)?Explanatory\s(?:Memorandum|Statement|Notes)"#),
        CiteElement("bill", "Bill", "Title and year of the Bill, not italicised", ", ${Bill Title Year}", #",\s(?:\#(P.italic)|[A-Z][^,;()*_\n]*?\s\d{4})"#) { m, _ in
            P.isItalic(m.bodyText) ? [m.flag("explanatory-italics", .warning, "In a citation of explanatory material the Bill's title is not italicised.", "ch 3", at: m.body..<m.to, put: P.plain(m.bodyText))] : []
        },
        CiteElement("jurisdiction", "Jurisdiction", "(Cth), (NSW) …", " (${Cth})", #"\s\(\#(P.jurisdiction)\)"#),
        CiteElement("pinpoint", "Pinpoint", "Page, paragraph, or both: “12”, “[45]”, “12 [45]”; several separated by commas", " ${1}",
                    #"\s(?:\#(P.pinPara)|\#(P.pinPage))(?:,\s(?:\#(P.pinPara)|\#(P.pinPage)))*"#, optional: true),
        P.shortTitle,
    ])
}
