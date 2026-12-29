import Foundation

/// One element of a citation, such as the volume of a report. Its pattern takes in what separates it from the last one.
struct CiteElement {
    var id: String, label: String, hint: String
    /// What starts it off. ${…} is to be typed over.
    var insert: String
    var pattern: Pattern
    var isOptional = false, repeats = false
    /// True if what matched is something else after all.
    var rejects: (Pattern.Match, CiteContext) -> Bool = { _, _ in false }
    var check: (CiteFound, CiteContext) -> [CiteIssue] = { _, _ in [] }

    init(_ id: String, _ label: String, _ hint: String, _ insert: String, _ pattern: String, optional: Bool = false, repeats: Bool = false,
         check: @escaping (CiteFound, CiteContext) -> [CiteIssue] = { _, _ in [] }) {
        (self.id, self.label, self.hint, self.insert, self.pattern) = (id, label, hint, insert, Pattern(pattern))
        (isOptional, self.repeats, self.check) = (optional, repeats, check)
    }

    init(_ id: String, _ label: String, _ hint: String, _ insert: String, _ pattern: String, rejects: @escaping (Pattern.Match, CiteContext) -> Bool,
         check: @escaping (CiteFound, CiteContext) -> [CiteIssue] = { _, _ in [] }) {
        self.init(id, label, hint, insert, pattern, check: check)
        self.rejects = rejects
    }

    /// The same, but for what is given.
    func with(hint: String? = nil, insert: String? = nil, _ pattern: String? = nil, check: ((CiteFound, CiteContext) -> [CiteIssue])? = nil) -> CiteElement {
        var new = self
        if let hint { new.hint = hint }
        if let insert { new.insert = insert }
        if let pattern { new.pattern = Pattern(pattern) }
        if let check { new.check = check }
        return new
    }
}

/// An element that was found, with offsets in the citation.
struct CiteFound {
    var id: String, from: Int, to: Int, text: String

    var isItalic: Bool { CiteParts.isItalic(text) }
    /// Where it starts after the comma or space before it.
    var body: Int { from + (Self.lead.first(text)?.text.length ?? 0) }
    var bodyText: String { text.cut(body - from..<text.length) }
    private static let lead = Pattern(#"^[,\s]*"#)

    /// An issue with it, or with a part of it. `put` is what to write there instead, or over `over`.
    func flag(_ rule: String, _ severity: CiteIssue.Severity, _ message: String, _ ref: String?, at: Range<Int>? = nil, put: String? = nil,
              over: Range<Int>? = nil, label: String? = nil) -> CiteIssue {
        let range = at ?? from..<to
        return CiteIssue(rule, severity, range, message, ref, fix: put.map { .init(range: over ?? range, text: $0, label: label) })
    }
}

struct CiteContext {
    var text: String
    /// The elements found so far. Of one that repeats, the last.
    var found: [String: CiteFound] = [:]
    /// Whether "See", "Cf" and so on come before it.
    var hasSignal: Bool
}

/// The patterns that citations are made of.
enum CiteParts {
    static let month = "(?:" + CiteData.months.joined(separator: "|") + ")"
    static let date = #"\d{1,2}\s\#(month)\s\d{4}"#
    static let italic = #"(?:\*[^*\n]+\*|_[^_\n]+_)"#
    static let openQuote = "['‘]", closeQuote = "['’]"
    /// A footnote on the page: "n 6", "nn 7–8".
    static let pinNote = #"(?:\snn?\s\d+(?:[–-]\d+)?)?"#
    /// "[23]" or "[4.12]". A span in one pair of brackets is read too, so that it can be marked.
    static let para = #"\[[\d.]+(?:[–-][\d.]+)?\]"#
    /// A page, which can have paragraphs: "6 [23]".
    static let pinPage = #"(?:\d{1,3}(?:,\d{3})+|\d+)(?:[–-]\d+)?(?:\s\#(para)(?:[–-]\#(para))?)?\#(pinNote)"#
    static let pinPara = #"\#(para)(?:[–-]\#(para))?\#(pinNote)"#
    static let pin = "(?:\(pinPara)|\(pinPage))"
    /// Of a book: chapters, parts and volumes too (r 6.4 and 6.5).
    static let bookPin = #"(?:(?:vol|bk)\s\d+(?:,\s(?:\#(pinPara)|\#(pinPage)))?|(?:chs?|pts?)\s[\dIVXLC]+(?:[–-][\dIVXLC]+)?(?:\s(?:chs?|pts?)\s[\dIVXLC]+)*|\#(pinPara)|\#(pinPage))"#
    private static let actUnit = #"(?:(?:\d+(?:[.-]\d+)*[A-Za-z]*|[IVXLC]+[A-Z]?|[A-Z]\d*)(?:\([0-9A-Za-z]+\))*|(?:\([0-9A-Za-z]+\))+)"#
    private static let actNumber = "\(actUnit)(?:[–-]\(actUnit))?"
    private static let actPart = #"\#(Pattern.any(CiteData.legislationParts))\s\#(actNumber)(?:(?:,\s|\sand\s|\sor\s)\#(actNumber))*"#
    /// "s 5(1)", "ss 180–4", "pt 2 div 3".
    static let actPin = #"\#(actPart)(?:\s\#(actPart))*"#
    static let jurisdiction = Pattern.any(CiteData.jurisdictions)
    /// Judges' offices, after and before a name (r 2.4.1).
    static let judgeTitles = "(?:CJ in Eq|CJ at CL|CJ Comm D|CJA|CJ|ACJ|AJJA|AJA|AJJ|AJ|AP|AsJ|AUJ|DCJ|FM|JJA|JJ|JA|JR|SJA|SJJ|SJ|SPJ|V-P|LJJ|LJ|MR|LC|JSC|PSC|DPSC|J|P|SM|DP|M|C)"
    static let judgePrefix = "(?:Commissioner|Judge|Magistrate|Master|Lord|Lady|Baroness|Baron|Viscount)"
    /// Anything in brackets that names a judge: "(Kitto J, Webb J agreeing at 591)".
    static let judgesPattern = #"\s\((?=[^()\n]*(?:\b\#(judgeTitles)\b|\b\#(judgePrefix)\s[A-Z]))(?:[^()\n]|\[[^\]\n]*\])*\)"#
    /// "(emphasis added)", "(Court of Appeal)".
    private static let notesPattern = #"\s\((?:emphasis added|emphasis in original|citations omitted|footnotes omitted|citations and footnotes omitted|during argument|(?=[^()\n]*\b(?:Court|Council|Tribunal|Commission)\b)[A-Z][^()\n]*)\)"#
    static let name = #"\p{Lu}[\p{L}\p{N}.'’&-]*(?:\s(?:\p{Lu}[\p{L}\p{N}.'’&-]*|of|the|for|on|and|in|into|to|with|from|at|by|under|de|van|von|der|den|di|da|le|la|du|bin|binti|et al\.?|&))*"#
    private static let authorName = #"\#(name)(?:\s\((?:Cth|NSW|Vic|Qld|WA|SA|Tas|ACT|NT)\))?"#
    static let authors = #"\#(authorName)(?:,\s\#(authorName))*(?:\s\((?:ed|eds)\))?"#
    /// ('*Mabo*'). Ones with the quotation marks inside the italics, or with none, are read too, to be marked.
    private static let shortPattern = #"\s\((?:\*\#(openQuote)[^'’*\n]+\#(closeQuote)\*|\#(openQuote)\*[^*\n]+\*\#(closeQuote)|\#(openQuote)[^'’\n]+\#(closeQuote)|[*_]?\p{Lu}[\p{L}\p{N}’-]*(?:\s\p{Lu}[\p{L}\p{N}’-]*){0,3}[*_]?(?=\)$))\)"#

    static func isItalic(_ text: String) -> Bool {
        let t = text.trimmed
        return (t.hasPrefix("*") && t.hasSuffix("*")) || (t.hasPrefix("_") && t.hasSuffix("_"))
    }

    static func plain(_ text: String) -> String { marks.removing(from: text.trimmed) }
    private static let marks = Pattern("^[*_]|[*_]$")

    // MARK: Elements that several kinds of source have

    static let pinpoints = CiteElement("pinpoint", "Pinpoint", "Page (“, 23”), paragraph (“, [23]”) or both (“, 6 [23]”), each optionally followed by its judge",
                                       ", ${pinpoint}", #",\s\#(pin)(?:\#(judgesPattern))?"#, optional: true, repeats: true)

    static let notes = CiteElement("note", "Note", "(emphasis added), (citations omitted), the court, (during argument)", " (${emphasis added})", notesPattern, optional: true, repeats: true)

    static let judges = CiteElement("judges", "Judicial officer", "Judge(s) the pinpoint refers to, eg (Brennan J)", " (${Name J})", judgesPattern, optional: true)

    static let shortTitle = CiteElement("short", "Short title", "Only if the source is cited again: ('*Short*') (AGLC4 r 1.4.4)", " ('*${Short Title}*')", shortPattern, optional: true) { m, _ in
        let inner = m.from + 2..<m.to - 1, shown = m.from + 1..<m.to
        if let x = quotesInside.first(m.text) {
            return [m.flag("short-title-quotes", .warning, "Put the inverted commas of a short title outside the italics: ('*Short Title*').", "r 1.4.4", at: shown, put: "\(x[1]!)*\(x[2]!)*\(x[3]!)", over: inner)]
        }
        if let bare = noQuotes.first(m.text) {
            let title = bare[1]!.isEmpty ? bare[2]! : "*\(bare[2]!)*"
            return [m.flag("short-title-quotes", .warning, "Put a short title in inverted commas: ('\(title)'), italicised if the source's title is.", "r 1.4.4", at: shown, put: "'\(title)'", over: inner)]
        }
        return []
    }
    private static let quotesInside = Pattern(#"^\s\(\*(['‘])([^'’*]+)(['’])\*\)$"#), noQuotes = Pattern(#"^\s\(([*_]?)([^'‘’*_]+)\1\)$"#)

    static let year = CiteElement("year", "Year", "(Year) for volume-numbered series, [Year] for year-organised series (AGLC4 r 2.2.1)", " (${Year})", #"(?:^|\s)(?:\(\d{4}\)|\[\d{4}\])"#)

    /// A span is read too, so that it can be marked: only the first page is given.
    static let firstPage = CiteElement("page", "Starting page", "First page of the source", " ${1}", #"\s\d+(?:[-–—]\d+)?"#) { m, _ in pageSpan(m, "ch 6") }

    static func pageSpan(_ m: CiteFound, _ ref: String) -> [CiteIssue] {
        guard let x = span.first(m.text), let first = x[2] else { return [] }
        let example = (Int(first) ?? 1) + 4
        return [m.flag("start-page-span", .warning, "Give only the starting page, “\(first)”. To refer to particular pages, add them as a pinpoint after a comma, eg “\(first), \(example)”.", ref,
                       at: m.from + 1..<m.to, put: "", over: m.from + 1 + first.length..<m.to, label: "Keep the starting page only")]
    }
    private static let span = Pattern(#"^(\s)(\d+)([-–—]\d+)$"#)

    static func url(optional: Bool, hint: String = "In angle brackets: <https://…>") -> CiteElement {
        CiteElement("url", "URL", hint, " <${https://}>", #"\s(?:<[^>\s]+>|https?:\/\/[^\s;]+?)(?=[.;]?$|;|\s\(|,\s)"#, optional: optional) { m, _ in
            m.text.trimmed.hasPrefix("<") ? [] : [m.flag("url-brackets", .error, "URLs go in angle brackets.", "ch 7", at: m.body..<m.to, put: "<\(m.text.trimmed)>")]
        }
    }
}
