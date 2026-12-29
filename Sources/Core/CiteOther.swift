import Foundation

/// Debates, treaties, and what is published in other ways (ch 7 and 8).
extension CiteSource {
    private typealias P = CiteParts
    private static let honours = Pattern(#"\s?\b(?:Senator|the Hon|The Hon|Hon|MP|MLC|MLA|MHR|QC|SC|KC)\b"#), bracketSpace = Pattern(#"\(\s+"#)

    static let hansard = CiteSource(kind: .hansard, label: "Parliamentary debates (Hansard)", ref: "ch 7", claimedBy: "title", example: "Commonwealth, *Parliamentary Debates*, House of Representatives, 4 June 2020, 4250 (Scott Morrison)", start: "${Commonwealth}, *Parliamentary Debates*, ${Senate}, ${1 January 2000}, ${1}", elements: [
        CiteElement("jurisdiction", "Jurisdiction", "Commonwealth, New South Wales, Victoria …", "${Commonwealth}",
                    "(?:Commonwealth|New South Wales|Victoria|Queensland|Western Australia|South Australia|Tasmania|Australian Capital Territory|Northern Territory)(?=,)"),
        CiteElement("title", "Parliamentary Debates", "*Parliamentary Debates* in italics", ", *Parliamentary Debates*", #",\s(?:\*Parliamentary Debates\*|_Parliamentary Debates_|Parliamentary Debates)"#) { m, _ in
            P.isItalic(m.bodyText) ? [] : [m.flag("hansard-italics", .error, "“Parliamentary Debates” is italicised.", "ch 7", at: m.from + 2..<m.to, put: "*Parliamentary Debates*")]
        },
        CiteElement("chamber", "Chamber", "Senate, House of Representatives, Legislative Assembly …", ", ${Senate}", #",\s(?:House of Representatives|Senate|Legislative Assembly|Legislative Council|House of Assembly)"#),
        CiteElement("date", "Date", "Day Month Year", ", ${1 January 2000}", #",\s\#(P.date)"#),
        CiteElement("page", "Page", "Page number of the Hansard", ", ${1}", #",\s\d+(?:[–-]\d+)?"#),
        CiteElement("speaker", "Speaker", "First and last name of the speaker, and position if relevant (AGLC4 r 7.5.1)", " (${Speaker Name})", #"\s\([^()\n]+\)"#, optional: true) { m, _ in
            let found = honours.all(m.text).map(\.text.trimmed)
            guard !found.isEmpty else { return [] }
            return [m.flag("hansard-speaker", .warning, "Leave out “\(found.joined(separator: "”, “"))”: give the speaker's first and last names only.", "r 7.5.1", at: m.from + 1..<m.to,
                           put: bracketSpace.replacing(honours.removing(from: m.text)) { _ in "(" }, over: m.from..<m.to)]
        },
    ])

    private static let versus = Pattern(#"\sv\s"#)

    static let treaty = CiteSource(kind: .treaty, label: "Treaty", ref: "ch 8", claimedBy: "series", example: "*Convention on the Rights of the Child*, opened for signature 20 November 1989, 1577 UNTS 3 (entered into force 2 September 1990) art 3",
                                   start: "*${Treaty Title}*, opened for signature ${1 January 2000}, ${1} UNTS ${1} (entered into force ${1 January 2000})", elements: [
        CiteElement("title", "Treaty title", "Title in italics", "*${Treaty Title}*", P.italic, rejects: { m, _ in versus.isIn(m.text) }),
        // Left out when it came into force on the day it was signed (r 8.3.2).
        CiteElement("opened", "Opened for signature", "opened for signature / signed Day Month Year", ", opened for signature ${1 January 2000}", #",\s(?:opened for signature|signed|adopted|concluded|done)\s\#(P.date)"#, optional: true),
        CiteElement("series", "Treaty series", "Volume, series and page, eg 1577 UNTS 3 or [1991] ATS 4", ", ${1} UNTS ${1}", #",\s(?:(?:\[\d{4}\]\s|\d+\s)[A-Z][A-Za-z .]*?\s\d+|[A-Z]{2,}\sNo\s\d+)"#),
        CiteElement("force", "Entry into force", "(entered into force Day Month Year) or (not yet in force)", " (entered into force ${1 January 2000})",
                    #"\s\((?:entered into force\s\#(P.date)|signed and entered into force\s\#(P.date)|not yet in force)[^()\n]*\)"#),
        CiteElement("pinpoint", "Pinpoint", "Article, eg art 3", " art ${1}", #"\s\#(P.actPin)"#, optional: true),
        P.shortTitle,
    ])

    static let newspaper = CiteSource(kind: .newspaper, label: "Newspaper article", ref: "ch 7", claimedBy: "paper", example: "Jane Smith, 'Headline of Article', *The Age* (Melbourne, 5 May 2020) 3", start: "${Author}, '${Headline}', *${Newspaper}* (${Place}, ${1 January 2000}) ${1}", elements: [
        P.author(optional: true), P.quotedTitle("Headline", before: #",\s"#, canLead: true),
        CiteElement("section", "Section", "Named section, if the newspaper is not consecutively paginated (AGLC4 r 7.11.1)", ", ${Section}", #"(?:^|,\s)[A-Z][\w ]*?(?=,\s[*_])"#, optional: true),
        P.italicTitle("paper", "Newspaper", "Name of the newspaper, in italics, including “The” from the masthead", isChecked: false),
        CiteElement("details", "Place and date", "(Place, Day Month Year), or (online, Day Month Year)", " (${Place}, ${1 January 2000})", #"\s\((?:[^(),\n]+,\s)?\#(P.date)\)"#),
        CiteElement("page", "Page", "Page number (print editions)", " ${1}", #"\s\d+"#, optional: true),
        P.url(optional: true, hint: "For online articles: <https://…>"), P.shortTitle,
    ])

    /// What is on the web, and so must have a URL.
    private static let onTheWeb = Pattern(#"^\s\((?:Web Page|Webpage|Blog Post|Blog|Online|Website|Podcast|Video|YouTube|Facebook|Twitter|X|Instagram|LinkedIn|Online Forum)\b"#, ignoringCase: true)
    private static let ordinal = Pattern(#"\b\d+(?:st|nd|rd|th)\s(?=[A-Z])"#)

    static let internet = CiteSource(kind: .internet, label: "Internet material", ref: "ch 7", claimedBy: "details", example: "Jane Smith, 'Title of Page' (Web Page, 1 May 2020) <https://example.org/page>", start: "${Author}, '${Title}' (${Web Page}, ${1 January 2000}) <${https://}>", elements: [
        P.author(optional: true), P.quotedTitle("Document title", before: #"\s\(|,\s"#, canLead: true),
        CiteElement("site", "Website", "Title of the website, in italics, if it differs from the author: , *Website Title*", ", *${Website Title}*", #",\s(?:\#(P.italic)|[A-Z][^,()<>\n]*?)(?=\s\()"#, optional: true) { m, _ in
            P.isItalic(m.bodyText) ? [] : [m.flag("site-italics", .warning, "The title of a website is italicised, like a book title.", "r 7.15", at: m.from + 2..<m.to, put: "*\(m.bodyText)*")]
        },
        CiteElement("details", "Document type and date", "(Web Page, Day Month Year), (Blog Post, Day Month Year) …", " (${Web Page}, ${1 January 2000})", #"\s\([A-Z][^()\n]*\)"#, rejects: { m, _ in !onTheWeb.isIn(m.text) }),
        CiteElement("pinpoint", "Pinpoint", "Page or paragraph, if the material has them", " ${pinpoint}", #"\s\#(P.pin)(?=\s<)"#, optional: true),
        P.url(optional: false), P.shortTitle,
    ])

    private static let pageAfterSpace = CiteElement("pinpoint", "Pinpoint", "Page or paragraph after a space", " ${pinpoint}", #"\s\#(P.pin)"#, optional: true)

    static let paper = CiteSource(kind: .paper, label: "Speech, paper or release", ref: "ch 7", claimedBy: "details", example: "Jane Smith, 'Title of Speech' (Speech, Law Council Conference, 1 May 2020) 4", start: "${Author}, '${Title}' (${Speech}, ${Event}, ${1 January 2000})", elements: [
        P.author(optional: true), P.quotedTitle("Title", before: #"\s\("#, canLead: true),
        CiteElement("details", "Document type and date", "(Speech, Event, Day Month Year), (Conference Paper, …), (Media Release, …), (Working Paper No 1, …)", " (${Speech}, ${Event}, ${1 January 2000})",
                    #"\s\((?:[A-Z][^()\n]*\d{4}|\#(P.date)|\d{4})\)"#, rejects: { m, _ in onTheWeb.isIn(m.text) }) { m, _ in
            // Conferences and lectures have no "23rd" (r 7.2.4 and 7.3).
            guard let x = ordinal.first(m.text) else { return [] }
            return [m.flag("conference-ordinal", .warning, "Leave out the ordinal number of a conference or lecture.", "r 7.2.4", at: m.from + x.from..<m.from + x.to - 1, put: "", over: m.from + x.from..<m.from + x.to)]
        },
        pageAfterSpace, P.url(optional: true), P.shortTitle,
    ])

    static let submission = CiteSource(kind: .submission, label: "Submission to an inquiry", ref: "ch 7", claimedBy: "submission",
                                       example: "Law Council of Australia, Submission No 12 to Senate Legal and Constitutional Affairs Legislation Committee, Parliament of Australia, *Inquiry into the Bill* (21 March 2018) 4",
                                       start: "${Author}, Submission No ${1} to ${Committee}, Parliament of Australia, *${Inquiry Title}* (${1 January 2000})", elements: [
        P.author(before: #"(?=,\sSubmission\b)"#),
        CiteElement("submission", "Submission number and recipient", ", Submission No 12 to the committee or body (and its parliament, eg Parliament of Australia)", ", Submission No ${1} to ${Committee}, Parliament of Australia",
                    #",\sSubmission(?:\sNo\s[\w./-]+)?\sto\s[^*;]+?(?=,\s[*_])"#),
        P.italicTitle("title", "Inquiry title", "Title of the inquiry, in italics", insert: ", *${Inquiry Title}*"),
        CiteElement("date", "Date", "(Day Month Year) the submission was made", " (${1 January 2000})", #"\s\((?:\#(P.date)|\#(P.month)\s\d{4}|\d{4})\)"#),
        pageAfterSpace, P.url(optional: true), P.shortTitle,
    ])
}
