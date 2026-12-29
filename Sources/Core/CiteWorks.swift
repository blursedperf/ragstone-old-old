import Foundation

/// Articles, chapters, books and reports (ch 4 to 7).
extension CiteSource {
    private typealias P = CiteParts

    // MARK: Journals

    /// "Australian L J", "Melb U L Rev".
    private static let shortened = Pattern(#"(?:^|\s)(?:[A-Z]{1,2}|Rev|Jnl|Jrnl|Univ|Aust|Austl|Int'?l|Comp|Crim|Const|Envtl?|Fam|Hum|Admin|Prop|Tech|Qtly|Bull|Ann|Soc|Pol|Stud)\.?(?=\s|$)"#)
    private static let small = Pattern("[a-z]"), leadingThe = Pattern(#"^The\s"#), issueGap = Pattern(#"^\s\d+\s\(\d"#), volumeOnly = Pattern(#"^\s\d+$"#)

    static let journal = CiteSource(kind: .journal, label: "Journal article", ref: "ch 5", claimedBy: "year", example: "Jane Smith, 'The Title of the Article' (2004) 28(1) *Melbourne University Law Review* 1, 12", start: "${Author}, '${Title}' (${Year}) ${Volume}(${Issue}) *${Journal Title}* ${1}", elements: [
        P.author(), P.quotedTitle("Article title", before: #"\s[[(]\d"#),
        P.year.with(hint: "(Year) if the journal has volume numbers, [Year] otherwise (AGLC4 r 5.3)", #"\s(?:\(\d{4}\)|\[\d{4}(?:–\d{2,4})?\])"#),
        // "28(1)", "66(1–2)", "133 (January)", or an issue alone.
        CiteElement("volume", "Volume (issue)", "Volume and issue, eg 28(1); issue only for year-organised journals, eg [2000] (1) (AGLC4 r 5.4)", " ${Volume}(${Issue})",
                    #"\s(?:\d+(?:\s?\(\d+(?:[–-]\d+)?\))?(?:\s\((?:\#(P.month)|Spring|Summer|Autumn|Winter|Fall)\))?|\((?:\d+(?:[–-]\d+)?|\#(P.month)|Spring|Summer|Autumn|Winter|Fall)\))(?=\s|$)"#, optional: true) { m, context in
            if let gap = issueGap.first(m.text) {
                let at = m.from + gap.to - 3
                return [m.flag("journal-issue-space", .warning, "No space between the volume and the issue: “44(2)”.", "r 5.4", at: m.from + 1..<m.to, put: "", over: at..<at + 1)]
            }
            guard volumeOnly.isIn(m.text), context.found["year"]?.text.contains("(") == true else { return [] }
            return [m.flag("journal-issue", .info, "Include the issue number after the volume, eg “40(1)”, if the journal has issues.", "r 5.4")]
        },
        CiteElement("journal", "Journal", "Full title of the journal, in italics, without a leading “The” (AGLC4 ch 5)", " *${Journal Title}*",
                    #"\s(?:\*[^*\n]+\*|_[^_\n]+_|[A-Z][A-Za-z&'’ .:()-]*?)(?=\s\d|\s\((?:forthcoming|advance)\)|$)"#, check: checkJournal),
        P.firstPage.with(hint: "First page of the article; (forthcoming) or (advance); for online journals the article number and page range, eg 416:1–19",
                         #"\s(?:\d+:\d+(?:–\d+)?|\d+(?:[-–—]\d+)?|\(forthcoming\)|\(advance\))"#) { m, _ in P.pageSpan(m, "r 5.6") },
        P.pinpoints, P.shortTitle,
    ])

    /// Its full title in italics, with no "The", no "&" and no subtitle (r 5.5).
    private static func checkJournal(_ m: CiteFound, _ context: CiteContext) -> [CiteIssue] {
        var out: [CiteIssue] = []
        let raw = m.bodyText, isItalic = P.isItalic(raw), from = isItalic ? m.body + 1 : m.body, to = isItalic ? m.to - 1 : m.to
        guard from < to else { return [] }
        let name = context.text.cut(from..<to), units = name as NSString
        if !isItalic { out.append(m.flag("journal-italics", .error, "Journal titles are italicised.", "r 5.5", at: m.body..<m.to, put: "*\(raw)*")) }
        if !small.isIn(name) || shortened.isIn(name) {
            return out + [m.flag("journal-abbreviation", .warning, "Give the journal's full title, not an abbreviation.", "r 5.5", at: from..<to)]
        }
        if leadingThe.isIn(name) { out.append(m.flag("journal-the", .error, "Leave out “The” at the start of a journal title.", "r 5.5", at: from..<from + 3, put: "", over: from..<from + 4)) }
        let amp = units.range(of: "&").location, colon = units.range(of: ":").location
        if amp != NSNotFound { out.append(m.flag("journal-ampersand", .warning, "Write “and”, not “&”, in a journal title.", "r 5.5", at: from + amp..<from + amp + 1, put: "and")) }
        if colon != NSNotFound, colon > 0 {
            out.append(m.flag("journal-subtitle", .info, "Omit the journal's subtitle, unless it is needed to identify the journal.", "r 5.5", at: from + colon..<to, put: ""))
        }
        return out.isEmpty ? P.checkCapitals(m, from..<to, context) : out
    }

    // MARK: Books

    private static let editorEnd = Pattern(#"\(([Ee]ds?\.?)\)$"#), wrongEditor = Pattern("[E.]")
    private static let details = #"\s\((?:[^()\n]|\([^()\n]*\))*?\d{4}\)"#

    static let chapter = CiteSource(kind: .chapter, label: "Chapter in an edited book", ref: "ch 6", claimedBy: "editors", example: "Jane Smith, 'Chapter Title' in Ali Khan (ed), *Book Title* (Federation Press, 2nd ed, 2015) 10, 15", start: "${Author}, '${Chapter Title}' in ${Editor} (ed), *${Book Title}* (${Publisher}, ${Year}) ${1}", elements: [
        P.author(), P.quotedTitle("Chapter title", before: #"\sin\s"#),
        CiteElement("editors", "Editor(s)", "in Name (ed) / in Name and Name (eds)", " in ${Editor Name} (ed)", #"\sin\s[^,()\n]+?\s\((?:[Ee]ds?\.?)\)"#) { m, _ in
            guard let ed = editorEnd.first(m.text)?[1], wrongEditor.isIn(ed) else { return [] }
            let fixed = ed.replacingOccurrences(of: ".", with: "").lowercased()
            return [m.flag("editor-abbrev", .error, "Write “(\(fixed))”: lower case, no full stop.", "ch 6", at: m.to - ed.length - 1..<m.to - 1, put: fixed)]
        },
        P.italicTitle("book", "Book title", "Title of the edited book, in italics"),
        CiteElement("publication", "Publication details", "(Publisher, edition, Year)", " (${Publisher}, ${Year})", details) { m, _ in checkPublication(m) },
        P.firstPage, P.pinpoints, P.shortTitle,
    ])

    static let book = CiteSource(kind: .book, label: "Book or report", ref: "ch 6 / ch 7", claimedBy: "publication", example: "Jane Smith, *Principles of Australian Law* (Federation Press, 3rd ed, 2018) 45", start: "${Author}, *${Title}* (${Publisher}, ${Year})", elements: [
        // A report can have no author (r 4.1.4 and 7.1.1).
        P.author(optional: true), P.italicTitle("title", "Title", "Title in italics (AGLC4 r 6.2)", insert: "*${Title}*", canLead: true),
        // With no author, "(1992)" after a title in italics is a case.
        CiteElement("publication", "Publication details", "Book: (Publisher, edition, Year). Report: (Report No 1, Month Year)", " (${Publisher}, ${Year})", details,
                    rejects: { m, context in context.found["author"] == nil && !letter.isIn(m.text) }) { m, context in checkPublication(m) + checkThesis(m, context) },
        CiteElement("pinpoint", "Pinpoint", "Page (“ 45”) or paragraph (“ [4.12]”) after a space", " ${pinpoint}", #"\s\#(P.bookPin)"#, optional: true),
        CiteElement("pinpoint-more", "Further pinpoint", "Another page or paragraph", ", ${pinpoint}", #",\s\#(P.bookPin)"#, optional: true, repeats: true) { m, context in
            // The first follows with no comma (r 6.4).
            guard context.found["pinpoint"] == nil, !volumeFirst.isIn(m.text) else { return [] }
            return [m.flag("book-pinpoint-comma", .error, "A pinpoint follows the publication details without a comma.", "r 6.4", at: m.from..<m.from + 1, put: "")]
        },
        P.url(optional: true), P.shortTitle,
    ])
    private static let letter = Pattern("[A-Za-z]"), volumeFirst = Pattern(#"^,\s(?:vol|bk)\b"#), thesis = Pattern(#"\b(?:Thesis|Dissertation)\b"#)

    private static func checkThesis(_ m: CiteFound, _ context: CiteContext) -> [CiteIssue] {
        guard let title = context.found["title"], thesis.isIn(m.text) else { return [] }
        return [m.flag("thesis-title", .error, "The title of a thesis goes in single quotation marks, not italics.", "r 7.2.5", at: title.body..<title.to, put: "'\(P.plain(title.bodyText))'")]
    }

    private static let publisherPart = Pattern(#"^\s\(([^,()]+),"#), notAPublisher = Pattern(#"\b(?:Report|Paper|Thesis|Dissertation|Inquiry|Submission|No)\b"#)
    private static let company = Pattern(#"\s(?:Pty|Ltd|Co|Inc|Limited|Company|Pty Ltd)$"#), edition = Pattern(#"\b(\d+(?:st|nd|rd|th))\s(edition|[Ee]dn?\.?|Ed\.?)(?=[,)])"#)
    private static let noComma = Pattern(#"[^,]\s\d{4}\)$"#), hasDate = Pattern(#"\(\d{4}\)$|\d{1,2}\s\w+\s\d{4}\)$|\b[A-Z][a-z]+\s\d{4}\)$"#)

    private static func checkPublication(_ m: CiteFound) -> [CiteIssue] {
        var out: [CiteIssue] = []
        // No "The" and no "Co" or "Ltd" (r 6.3.1).
        if let publisher = publisherPart.first(m.text)?[1], !notAPublisher.isIn(publisher) {
            let at = m.from + 2
            if leadingThe.isIn(publisher) { out.append(m.flag("publisher-the", .warning, "Leave out “The” at the start of a publisher's name.", "r 6.3.1", at: at..<at + 3, put: "", over: at..<at + 4)) }
            if let x = company.first(publisher) {
                out.append(m.flag("publisher-corporate", .warning, "Leave out corporate status in a publisher's name (“Lawbook”, not “Lawbook Co”).", "r 6.3.1", at: at + x.from + 1..<at + x.to, put: "", over: at + x.from..<at + x.to))
            }
        }
        if let ed = edition.first(m.text)?.range(2), m.text.cut(ed) != "ed" {
            out.append(m.flag("edition", .error, "Write the edition as “2nd ed”.", "ch 6", at: m.from + ed.lowerBound..<m.from + ed.upperBound, put: "ed"))
        }
        if noComma.isIn(m.text), !hasDate.isIn(m.text) { out.append(m.flag("publication-comma", .warning, "Separate the publisher and year with a comma.", "ch 6")) }
        return out
    }
}
