import Foundation

/// Cases (ch 2).
extension CiteSource {
    private typealias P = CiteParts
    private static let pageOnly = Pattern(#"^,\s\d"#), fourDigits = Pattern(#"^\d{4}$"#), stop = Pattern(#"\."#)
    private static let numberSpan = Pattern(#"^(¶)?\s?(\d+)[-–—](\d+)$"#)

    static let caseNeutral = CiteSource(kind: .caseNeutral, label: "Case (medium neutral citation)", ref: "r 2.3", claimedBy: "court", example: "*Love v Commonwealth* [2020] HCA 3, [81]", start: "*${Party v Party}* [${Year}] ${HCA} ${1}", elements: [
        P.caseName,
        P.year.with(hint: "Year of judgment in square brackets (AGLC4 r 2.3.1)", insert: " [${Year}]") { m, _ in
            m.text.contains("(") ? [m.flag("mnc-brackets", .error, "The year of a medium neutral citation goes in square brackets.", "r 2.3.1", at: m.body..<m.to, put: "[\(yearText(m))]")] : []
        },
        CiteElement("court", "Court identifier", "eg HCA, FCAFC, NSWCA, VSCA, QCA (AGLC4 r 2.3.1)", " ${HCA}", #"\s[A-Z][A-Za-z0-9]*(?:\s(?:Civ|Crim|Admin|Ch|Fam|QB|KB|Comm|Pat|TCC))?"#,
                    rejects: { m, _ in !CiteData.courts.contains(m.text.trimmed) }),
        CiteElement("number", "Judgment number", "Number of the judgment", " ${1}", #"\s\d+"#),
        // The comma before a paragraph can be missing, so that it can be marked.
        P.pinpoints.with(hint: "Paragraph in square brackets, eg “, [23]”", insert: ", [${1}]", #"(?:,\s|\s(?=\[))\#(P.pin)(?:\#(P.judgesPattern))?"#) { m, _ in
            if !m.text.hasPrefix(",") {
                return [m.flag("mnc-pinpoint-comma", .error, "Put a comma between the judgment number and the paragraph: “HCA 3, [81]”.", "r 2.3.1", at: m.from + 1..<m.to, put: ",", over: m.from..<m.from, label: "Add comma")]
            }
            return pageOnly.isIn(m.text) ? [m.flag("mnc-pinpoint", .warning, "Pinpoints to a medium neutral citation are paragraph numbers in square brackets.", "r 2.3.1", at: m.from + 2..<m.to, put: "[\(m.text.dropFirst(2))]")] : []
        },
        P.judges, P.notes, P.shortTitle,
    ])

    static let caseReported = CiteSource(kind: .caseReported, label: "Case (reported)", ref: "r 2.2", claimedBy: "series", example: "*Mabo v Queensland [No 2]* (1992) 175 CLR 1, 30", start: "*${Party v Party}* (${Year}) ${Volume} ${CLR} ${1}", elements: [
        P.caseName, P.year,
        CiteElement("volume", "Volume", "Volume number (omit for year-organised series without volumes)", " ${Volume}", #"\s\d+(?=\s[A-Z]|$)"#, optional: true),
        CiteElement("series", "Law report series", "Abbreviation of the report series, eg CLR, ALR, NSWLR, VR (AGLC4 r 2.2.2)", " ${CLR}",
                    #"\s(?:(?:[A-Z]\.\s?){2,}(?:[A-Z][a-z]*\.?)?|[A-Z][A-Za-z'’]*\.?(?:\s(?:\([A-Z][A-Za-z]*\)|[A-Z][A-Za-z'’]*\.?|\d[a-z]{1,2}))*?)(?=\s\d|\s¶|$)"#,
                    rejects: { m, _ in CiteData.courts.contains(m.text.trimmed) }, check: checkSeries),
        // A CCH reference with no ¶ or with a dash is read too, to be marked. A page can be "21,195".
        P.firstPage.with(hint: "First page, or the report's unique reference (eg ¶81-161 in the Aust Torts Reports)", #"\s(?:¶\s?\d+[-–—]\d+|\d{1,3}(?:,\d{3})+|\d+(?:[-–—]\d+)?)"#, check: checkReportPage),
        P.pinpoints, P.judges, P.notes, P.shortTitle,
    ])

    private static func yearText(_ year: CiteFound) -> String { String(year.text.trimmed.dropFirst().dropLast()) }

    /// Whether the year's brackets suit the series.
    private static func checkSeries(_ m: CiteFound, _ context: CiteContext) -> [CiteIssue] {
        var out: [CiteIssue] = []
        let series = m.text.trimmed
        if let year = context.found["year"] {
            let isRound = year.text.contains("("), y = yearText(year)
            func flag(_ message: String, _ new: String) { out.append(m.flag("year-brackets", .error, message, "r 2.2.1", at: year.body..<year.to, put: new)) }
            if isRound, CiteData.yearSeries.contains(series) {
                flag("\(series) is organised by year: put the year in square brackets.", "[\(y)]")
            } else if !isRound, CiteData.volumeSeries.contains(series) {
                flag("\(series) is organised by volume: put the year in round brackets.", "(\(y))")
            } else if let from = CiteData.volumeSeriesFrom[series], fourDigits.isIn(y), let n = Int(y) {
                if !isRound, n >= from { flag("\(series) is organised by volume from \(from): put the year in round brackets.", "(\(y))") }
                if isRound, n < from { flag("\(series) was organised by year before \(from): put the year in square brackets.", "[\(y)]") }
            }
        }
        if series.contains(".") {
            out.append(m.flag("series-full-stops", .warning, "Report series abbreviations take no full stops.", "Part I", at: m.body..<m.to, put: stop.removing(from: series)))
        }
        return out
    }

    private static func checkReportPage(_ m: CiteFound, _ context: CiteContext) -> [CiteIssue] {
        let series = context.found["series"]?.text.trimmed ?? "", year = context.found["year"], hasVolume = context.found["volume"] != nil
        if let span = numberSpan.first(m.text.trimmed), let a = span[2], let b = span[3] {
            // Marked with ¶, in a CCH series, or shaped like its references where there is no volume.
            guard span[1] != nil || CiteData.cchSeries.contains(series) || (!hasVolume && a.count == 2 && b.count == 3) else { return P.pageSpan(m, "r 2.2.3") }
            var out: [CiteIssue] = []
            let want = "¶\(a)-\(b)"
            if m.text.trimmed != want {
                out.append(m.flag("cch-reference", .error, "\(series.isEmpty ? "This report" : series) numbers each decision with a unique reference, not a page: write it with a paragraph mark and a hyphen, “\(want)”.", "r 2.2.3",
                                  at: m.body..<m.to, put: want, label: "Write \(want)"))
            }
            if let year, year.text.contains("[") {
                let y = yearText(year)
                out.append(m.flag("year-brackets", .warning, "\(series.isEmpty ? "A report cited by unique reference" : series) has no volumes: give the year in round brackets, “(\(y))”, as AGLC4's examples do.", "r 2.2.1",
                                  at: year.body..<year.to, put: "(\(y))"))
            }
            return out
        }
        // A series by volume needs one, unless its decisions are numbered.
        guard let year, year.text.contains("("), !hasVolume, !CiteData.cchSeries.contains(series) else { return [] }
        return [m.flag("volume-missing", .error, "A year in round brackets must be followed by a volume number.", "r 2.2.1", at: year.body..<(context.found["series"]?.to ?? m.to))]
    }

    static let caseUnreported = CiteSource(kind: .caseUnreported, label: "Case (unreported, no medium neutral citation)", ref: "r 2.3", claimedBy: "court", example: "*R v Smith* (Supreme Court of Victoria, Smith J, 12 March 1990)", start: "*${Party v Party}* (${Court}, ${Judge J}, ${1 January 2000})", elements: [
        P.caseName,
        CiteElement("court", "Court", "Full name of the court, eg (Supreme Court of Victoria", " (${Court}", #"\s\((?!\d)[A-Z][^,()\n]*(?=,)"#),
        // Several judges have commas between them, and a proceeding has a number (r 2.3.3).
        CiteElement("judge", "Judicial officer", "eg Smith J; for a proceeding with no judgment, the proceeding number (eg VID725/2014)", ", ${Name J}",
                    #",\s(?:[^()\n]*?\b(?:\#(P.judgeTitles)|\#(P.judgePrefix)\s[A-Z][a-z]+)|[A-Z]{1,5}\d+\/\d{4})(?=,\s(?:commenced\s)?\d)"#),
        CiteElement("date", "Date of judgment", "Day Month Year", ", ${1 January 2000}", #",\s(?:commenced\s)?\#(P.date)"#),
        CiteElement("close", "Closing bracket", ")", ")", #"\)"#),
        P.pinpoints.with(hint: "Page or [paragraph] after a space", insert: " ${pinpoint}", #"\s\#(P.pin)"#),
    ])
}
