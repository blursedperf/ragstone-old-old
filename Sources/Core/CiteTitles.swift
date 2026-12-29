import Foundation

/// Authors and titles, and how a title is capitalised.
extension CiteParts {
    static func author(optional: Bool = false, before: String = #"(?=,\s*(?:['‘"“*_]|$)|$)"#) -> CiteElement {
        CiteElement("author", "Author", "Name as it appears on the source, eg Jane Smith and Ali Khan (AGLC4 r 4.1)", "${Author Name}", authors + before, optional: optional, check: checkAuthor)
    }

    private static let editors = Pattern(#"\s\((?:ed|eds)\)$"#), between = Pattern(#",\s|\sand\s"#), space = Pattern(#"\s+"#), etAl = Pattern(#"\bet al\b"#), etAlStop = Pattern(#"\bet al\."#)
    private static let body = Pattern(#"^(?:Department|Commission|Council|Committee|Office|Ministry|Institute|Association|Society|Authority|Agency|Bureau|Parliament|Government|University|Centre|Center|Foundation|Board|Tribunal|Court)\b"#)
    private static let ampersand = Pattern(" & ")

    private static func checkAuthor(_ m: CiteFound, _: CiteContext) -> [CiteIssue] {
        var out: [CiteIssue] = []
        if let amp = ampersand.first(m.text) {
            let at = m.from + amp.from + 1
            out.append(m.flag("author-and", .warning, "Join authors with “and”, not “&”.", "r 4.1", at: at..<at + 1, put: "and"))
        }
        let names = between.split(editors.removing(from: m.text)).map(\.trimmed).filter { !$0.isEmpty }
        // A body can have commas in its name, so these are only counted when every one could be a person's.
        if names.count >= 4, names.allSatisfy({ space.split($0).count >= 2 }), !body.isIn(names[0]), !etAl.isIn(m.text) {
            out.append(m.flag("et-al-four", .warning, "With four or more authors, give the first author followed by “et al”.", "r 4.1", put: "\(names[0]) et al"))
        }
        if let stop = etAlStop.first(m.text) {
            out.append(m.flag("et-al", .error, "“et al” takes no full stop.", "r 4.1", at: m.from + stop.from..<m.from + stop.to, put: "et al"))
        }
        return out
    }

    // MARK: Capitals

    private static let word = Pattern(#"[\p{L}\p{N}][\p{L}\p{N}'’]*|[:?!—–]"#), lower = Pattern(#"^[\p{Ll}][\p{Ll}'’]*$"#), notATitle = Pattern(#"https?:|<|\d{4}"#)

    /// The title with every word capitalised but articles, conjunctions and prepositions, which are only when they come
    /// first or after a colon (r 1.7). Words with capitals or numbers in them, such as iPhone, are left. Nil if it is
    /// right already.
    static func titleCase(_ title: String) -> String? {
        var isFirst = true, isChanged = false
        let out = word.replacing(title) { match in
            let w = match.text
            if ":?!—–".contains(w) { isFirst = true; return w }
            let wasFirst = isFirst
            isFirst = false
            guard lower.isIn(w), wasFirst || !CiteData.minorWords.contains(w) else { return w }
            isChanged = true
            return w.prefix(1).uppercased() + w.dropFirst()
        }
        return isChanged ? out : nil
    }

    static func checkCapitals(_ m: CiteFound, _ range: Range<Int>, _ context: CiteContext) -> [CiteIssue] {
        guard !range.isEmpty else { return [] }
        let title = context.text.cut(range)
        guard !notATitle.isIn(title), let fixed = titleCase(title) else { return [] }
        return [m.flag("title-case", .warning, "Capitalise the title: “\(fixed.filter { $0 != "*" && $0 != "_" })”.", "r 1.7", at: range, put: fixed)]
    }

    // MARK: Titles

    private static let doubleStart = Pattern("^[\"“]"), doubleEnd = Pattern("[\"”]$")

    static func quotedTitle(_ label: String, before follow: String, canLead: Bool = false) -> CiteElement {
        CiteElement("title", label, "Title in single quotation marks, capitalised (AGLC4 r 4.2)", canLead ? "'${Title}'" : ", '${Title}'",
                    (canLead ? #"(?:^|,\s)"# : #",\s"#) + #"["“'‘].*?["”'’](?=\#(follow)|$)"#) { m, context in
            let title = m.bodyText
            if doubleStart.isIn(title) || doubleEnd.isIn(title) {
                return [m.flag("title-quotes", .error, "Titles of articles and chapters take single quotation marks.", "r 1.5.1", at: m.body..<m.to, put: "'\(title.dropFirst().dropLast())'")]
            }
            return checkCapitals(m, m.body + 1..<max(m.body + 1, m.to - 1), context)
        }
    }

    static func italicTitle(_ id: String, _ label: String, _ hint: String, insert: String = ", *${Title}*", canLead: Bool = false, isChecked: Bool = true) -> CiteElement {
        CiteElement(id, label, hint, insert, (canLead ? #"(?:^|,\s)"# : #",\s"#) + italic) { m, context in
            isChecked ? checkCapitals(m, m.body + 1..<m.to - 1, context) : []
        }
    }
}
