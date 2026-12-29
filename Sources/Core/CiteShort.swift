import Foundation

/// References to what has been cited before (r 1.4), and how a citation is matched.
extension CiteSource {
    private typealias P = CiteParts
    private static let rightNote = Pattern(#"^\s\(n\s\d"#), number = Pattern(#"\d+"#)

    static let ibid = CiteSource(kind: .ibid, label: "Ibid", ref: "r 1.4.3", claimedBy: "ibid", example: "Ibid 45", start: "Ibid", elements: [
        CiteElement("ibid", "Ibid", "“Ibid” (capitalised unless it follows a signal)", "Ibid", #"[*_][Ii]bid\.?[*_]|[Ii]bid\.?"#, check: checkIbid),
        CiteElement("pinpoint", "Pinpoint", "New pinpoint after a space, eg “Ibid 45”, “Ibid [12]”, “Ibid s 5”, “Ibid 222, 239”", " ${pinpoint}", #",?\s(?:\#(P.actPin)|\#(P.pin)(?:,\s\#(P.pin))*)"#, optional: true) { m, _ in
            m.text.hasPrefix(",") ? [m.flag("ibid-comma", .error, "No comma between “Ibid” and the pinpoint.", "r 1.4.3", at: m.from..<m.from + 1, put: "")] : []
        },
        P.judges,
    ])

    private static func checkIbid(_ m: CiteFound, _ context: CiteContext) -> [CiteIssue] {
        var out: [CiteIssue] = []
        let isLast = m.to == context.text.length, right = context.hasSignal ? "ibid" : "Ibid"
        if !m.text.lowercased().hasPrefix("i") {
            // One fix for it all, so that it can't overlap another.
            var word = right + m.text.dropFirst(5).dropLast()
            if word.hasSuffix("."), !isLast { word.removeLast() }
            return [m.flag("ibid-italics", .error, "“Ibid” is not italicised.", "r 1.4.3, 1.8.3", put: word)]
        }
        if !m.text.hasPrefix(right) {
            out.append(m.flag("ibid-case", .error, context.hasSignal ? "“ibid” is lower case after an introductory signal." : "“Ibid” is capitalised at the start of a footnote.", "r 1.4.3", put: right, over: m.from..<m.from + 4))
        }
        if m.text.hasSuffix("."), !isLast { out.append(m.flag("ibid-stop", .error, "“Ibid” takes no full stop.", "r 1.4.3", at: m.to - 1..<m.to, put: "")) }
        return out
    }

    static let subsequent = CiteSource(kind: .subsequent, label: "Subsequent reference", ref: "r 1.4.1", claimedBy: "n", example: "*Mabo* (n 3) 30", start: "${Short Title or Author Surname} (n ${1})", elements: [
        // "*Mabo*", "Smith", or with several works by one author "Smith, *Principles*".
        CiteElement("short", "Short title or author", "Case short title in italics, or author surname (and short title, for an author of several works)", "${Short title}",
                    #"(?:\*[^*\n]+\*|_[^_\n]+_|\#(P.name)(?:\s\((?:ed|eds)\))?(?:,\s(?:\*[^*\n]+\*|_[^_\n]+_|['‘][^'’\n]+['’]))?)(?=\s\((?:n|fn|note|supra n)\.?\s?\d|\s?$)"#),
        CiteElement("n", "Footnote cross-reference", "(n X), where X is the footnote with the full citation", " (n ${1})", #"\s\((?:n|fn|note|supra n)\.?\s?\d+\)"#) { m, _ in
            rightNote.isIn(m.text) ? [] : [m.flag("n-format", .error, "Cross-references are written “(n X)”.", "r 1.4.1", at: m.from + 1..<m.to, put: "(n \(number.first(m.text)!.text))")]
        },
        CiteElement("pinpoint", "Pinpoint", "After a space, no comma: “(n 3) 30” or “(n 3) [12]”", " ${pinpoint}", #",?\s(?:\#(P.actPin)|\#(P.pin))(?:,\s\#(P.pin))*"#, optional: true) { m, _ in
            m.text.hasPrefix(",") ? [m.flag("n-comma", .error, "No comma between “(n X)” and the pinpoint.", "r 1.4.1", at: m.from..<m.from + 1, put: "")] : []
        },
        P.judges,
    ])

    /// Where two suit a citation as well, the first is taken.
    static let all = [ibid, hansard, explanatory, legislation, caseNeutral, caseReported, caseUnreported, treaty, journal, chapter, newspaper, submission, internet, paper, book, subsequent, legislationShort]

    // MARK: Matching

    /// How far a text goes as a citation of one kind.
    struct Match {
        var source: CiteSource
        var found: [CiteFound] = []
        var length = 0
        /// The first element that is still to come, or the number of them if there is none.
        var next: Int
        /// Whether it has everything it must have.
        var isComplete = true
        var isClaimed = false
        var issues: [CiteIssue] = []

        func text(_ id: String) -> CiteFound? { found.first { $0.id == id } }
    }

    func match(_ text: String, hasSignal: Bool) -> Match {
        let units = text as NSString
        var context = CiteContext(text: text, hasSignal: hasSignal), match = Match(source: self, next: elements.count)
        for (n, element) in elements.enumerated() {
            var isFound = false
            while match.length < units.length, let m = element.pattern.match(units, at: match.length), m.to > m.from, !element.rejects(m, context) {
                let found = CiteFound(id: element.id, from: m.from, to: m.to, text: m.text)
                match.found.append(found)
                context.found[element.id] = found
                match.issues += element.check(found, context)
                (match.length, isFound) = (m.to, true)
                if !element.repeats { break }
            }
            if !isFound, !element.isOptional { (match.next, match.isComplete) = (n, false); break }
        }
        if match.isComplete {
            for n in elements.indices.reversed() {
                if context.found[elements[n].id] != nil, !elements[n].repeats { break }
                match.next = n
            }
        }
        match.isClaimed = context.found[claimedBy] != nil
        return match
    }
}
