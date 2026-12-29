import Foundation

/// The rules of style, in the order they are looked for.
extension CiteStyle {
    private static let month = CiteParts.month
    private static let signalFor = ["Contra": "But see", "Compare": "Cf", "Eg,": "See, eg,"]
    private static let sectionBefore = Pattern(#"(?:\b(?:ss?|regs?|rr?)\s|¶)\d+$"#), openPara = Pattern(#"\[\d+$"#), closePara = Pattern(#"^\d+\]"#)
    private static let monthAfter = Pattern(#"^\s\#(month)"#), stops = Pattern(#"[.\s]"#)
    private static func target(_ m: Pattern.Match) -> String { m["target"] ?? m.text }
    private static func latin(_ text: String) -> String { text.hasPrefix("et") ? "et al" : text.replacingOccurrences(of: ".", with: "") }
    /// What comes before the marked part, and after it.
    private static func before(_ m: Pattern.Match) -> String { m.source.substring(to: m.range("target")!.lowerBound) }
    private static func after(_ m: Pattern.Match) -> String { m.source.substring(from: m.range("target")!.upperBound) }

    static let rules: [CiteStyle] = spans + names + parts + quotations + words + dates

    private static let spans = [
        CiteStyle("double-quotes", .warning, "r 1.5.1", Pattern("[\"“”]"), "Use single quotation marks; double quotation marks are only for quotes within quotes.") { $0.text == "“" ? "‘" : $0.text == "”" ? "’" : "'" },
        // A hyphen is right in "s 20-110" (r 3.1.4) and "¶41-703", and para-span sees to "[3-5]".
        CiteStyle("en-dash", .warning, "r 1.6.3", Pattern(#"(?:\d|\])(?<target>-|—)(?=\d|\[)"#), "Spans of numbers take an en dash (–), not a hyphen.") { _ in "–" }
            .unless { sectionBefore.isIn(before($0)) || (openPara.isIn(before($0)) && closePara.isIn(after($0))) },
        CiteStyle("span-digits", .warning, "r 1.1.7", Pattern(#"(?:^|[^\d.[\]\w/])(?<target>(\d+)–(\d+))(?![\d\]])"#), saying: { "Give only the digits needed in the second number of a span: “\(shortSpan($0))”." }, fix: shortSpan)
            // "21–22 September" is given in full (r 1.11.4).
            .unless { shortened($0[2]!, $0[3]!) == nil || monthAfter.isIn($0.after) }.outsideTitles,
        CiteStyle("para-span", .error, "r 1.1.7", Pattern(#"\[(?<target>(\d+)[–-](\d+))\]"#), saying: { "Give each paragraph of a span in its own brackets: “[\($0[2]!)]–[\(lengthened($0[2]!, $0[3]!))]”." }) { "\($0[2]!)]–[\(lengthened($0[2]!, $0[3]!))" },
    ]
    private static func shortSpan(_ m: Pattern.Match) -> String { "\(m[2]!)–\(shortened(m[2]!, m[3]!) ?? m[3]!)" }

    private static let names = [
        CiteStyle("signal-unknown", .warning, "r 1.2", Pattern(#"^(?<target>Contra\b|Compare\b|Eg,)"#), saying: { "“\(target($0).replacingOccurrences(of: ",", with: ""))” is not an AGLC4 introductory signal: use “\(signalFor[target($0)]!)”." }) { signalFor[target($0)]! },
        // "H. L. A. Hart" (r 1.6.1 and 4.1.1).
        CiteStyle("initials", .warning, "r 1.6.1", Pattern(#"(?:^|[\s(,])(?<target>[A-Z]\.(?:\s?[A-Z]\.)*)\s(?=[A-Z][a-z])"#), "Initials take no full stops or spaces (“HLA Hart”).") { stops.removing(from: target($0)) },
        CiteStyle("comma-before-details", .error, "r 1.1.3", Pattern(#"(?<=[*_'’])(?<target>,)\s(?=[([]\d{4}[)\]]|\([^()\n]*\d{4}\)|\(n\s\d)"#), "No comma between a title and the brackets that follow it.") { _ in "" },
        CiteStyle("pinpoint-case", .warning, "r 3.1.4", Pattern(#"(?<=\)\s|\d\s)(?<target>Pts?|Divs?|Sub-divs?|Schs?|Chs?|Cls?|Regs?|Arts?|Items?|Paras?|Apps?)(?=\s[\dIVXLC]+[A-Z]?\b)"#), saying: { "Pinpoint designators are lower case in a citation: “\(target($0).lowercased())”." }) { target($0).lowercased() },
        CiteStyle("judge-title", .warning, "r 2.4.1", Pattern(#"\((?<target>(Chief\s)?Justice\s([A-Z][\p{L}’'-]+))(?=[),])"#), saying: { "Give the judge's name and title: “\(judge($0))”." }, fix: judge),
        CiteStyle("judge-stop", .warning, "r 2.4.1", Pattern(#"[\p{Ll}’']\s(?<target>(?:CJ|ACJ|DCJ|JJA|JJ|JA|AJA|AJ|J|P|LJJ|LJ|MR)\.)(?=\)|,\s|\sand\s|\s\p{Ll})"#), saying: { "“\(target($0).dropLast())” takes no full stop." }) { String(target($0).dropLast()) },
        CiteStyle("pinpoint-ff", .error, "r 1.1.7", Pattern(#"(?<=\d)(?<target>\s?ff\.?|\set\s(?:seq|sqq)\.?)(?=[\s,.;)]|$)"#), "Give the pages or paragraphs referred to as a span (“30–5”), not “ff” or “et seq”."),
        CiteStyle("accessed-date", .error, "r 7.15", Pattern(#"(?<target>,?\s\(?(?:last\s)?(?:accessed|viewed|retrieved|visited)(?:\son)?\s\d{1,2}\s\#(month)\s\d{4}\)?)"#, ignoringCase: true), "AGLC4 does not give the date a web page was accessed: leave it out.") { _ in "" },
        CiteStyle("per-judge", .error, "r 2.4.1", Pattern(#"\((?<target>per\s)(?=[A-Z])"#), "“Per” is not used before a judicial officer's name.") { _ in "" },
        CiteStyle("weekday-comma", .warning, "r 1.11.1", Pattern(#"\b(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)(?<target>,)\s(?=\d{1,2}\s\#(month))"#), "No comma between the day of the week and the date.") { _ in "" },
    ]
    private static func judge(_ m: Pattern.Match) -> String { "\(m[3]!) \(m[2] == nil ? "J" : "CJ")" }

    private static let parts = [
        CiteStyle("pinpoint-space", .warning, "r 3.1.4", Pattern(#"(?:^|[\s(])(?<target>(?:ss?|regs?|rr?|cls?|pts?|divs?|schs?|arts?)(?=\d))"#), "Separate the pinpoint designation and number with a space: “s 5”.") { target($0) + " " },
        CiteStyle("subsection-space", .warning, "r 3.1.4", Pattern(#"\b(?:ss?|regs?|rr?|cls?)\s\d+[A-Z]*(?<target>\s)(?=\([0-9a-z]{1,4}\))"#), "No space between a section number and its subsection: “s 2(3)”.") { _ in "" },
    ]

    private static let quotations = [
        CiteStyle("ellipsis-dots", .warning, "r 1.5.3", Pattern(#"(?<target>\.\s?\.\s?\.)"#), "Use an ellipsis character (…), with a space either side.") { _ in "…" },
        CiteStyle("ellipsis-leader", .warning, "r 1.5.3", Pattern(#"['‘"“](?<target>…\s?)"#), "Do not start a quotation with an ellipsis.") { _ in "" },
        CiteStyle("ellipsis-stop", .warning, "r 1.5.3", Pattern(#"…(?<target>\s?\.)"#), "No full stop after an ellipsis.") { _ in "" },
        CiteStyle("ellipsis-space", .warning, "r 1.5.3", Pattern(#"(?<=[\p{L}\p{N}])(?<target>…)|…(?=[\p{L}\p{N}])"#), "Put a space on each side of an ellipsis.", fix: spaced),
        // Words in the Macquarie Dictionary are not in italics (r 1.8.3).
        CiteStyle("latin-not-italic", .warning, "r 1.8.3", Pattern(#"(?<target>[*_](?:et al|inter alia|prima facie|bona fide|ab initio|ad hoc|ad idem|amicus curiae|caveat emptor|de facto|de jure|ex gratia|ex parte|ex post facto|habeas corpus|laissez-faire|non est factum|obiter dictum|per se|quid pro quo|raison d’être|ratio decidendi|res ipsa loquitur|sui generis|terra nullius|ultra vires|vice versa|vis-a-vis)[*_])"#),
                  saying: { "“\(target($0).dropFirst().dropLast())” is not italicised." }) { String(target($0).dropFirst().dropLast()) },
        CiteStyle("latin-italic", .warning, "r 1.8.3", Pattern(#"(?:^|[^*_\w])(?<target>contra proferentem|ex ante|jus ad bellum|lex fori|ne bis in idem|quantum meruit|stare decisis)(?![*_\w])"#), saying: { "“\(target($0))” is italicised." }) { "*\(target($0))*" }.outsideTitles,
        CiteStyle("signal-comma", .warning, "r 1.2", Pattern(#"^(?:See(?: also| especially| generally)?|Cf|But see|Contra)(?<target>,)\s(?!eg,)"#), "An introductory signal is not followed by a comma (except “See, eg,”).") { _ in "" },
    ]

    private static let letter = Pattern(#"^[\p{L}\p{N}]"#)
    /// With a space on the sides that have a letter.
    private static func spaced(_ m: Pattern.Match) -> String { (m["target"] == nil ? "" : " ") + "…" + (letter.isIn(m.after) ? " " : "") }

    private static let words = [
        CiteStyle("page-abbrev", .error, "ch 2", Pattern(#"\s(?<target>pp?\.?\s)(?=\d)"#), "Page pinpoints are not preceded by “p” or “pp”.") { _ in "" },
        CiteStyle("at-pinpoint", .error, "ch 2", Pattern(#"[\d\])*_'’](?<target>,?\sat\s)(?=\d|\[)"#), "AGLC4 pinpoints follow a comma; “at” is not used.") { _ in ", " },
        CiteStyle("para-pinpoint", .warning, "ch 2", Pattern(#"\s(?<target>(?:paras?|¶)\.?\s(\d+)(?:[–-](\d+))?)"#), "Pinpoint paragraphs of judgments as [23], not “para 23”.") { m in m[3].map { "[\(m[2]!)]–[\($0)]" } ?? "[\(m[2]!)]" },
        CiteStyle("section-symbol", .error, "r 3.1.4", Pattern(#"§§?\s?"#), "Use “s” (or “ss”), not “§”.") { $0.text.hasPrefix("§§") ? "ss " : "s " },
        // A sentence starts with "Section" in full.
        CiteStyle("section-word", .warning, "r 3.1.4", Pattern(#"(?:[^.!?\s]\s|[(])(?<target>(?:[Ss]ections?|[Ss]ecs?\.?|s\.|ss\.)\s?)(?=\d)"#), "Abbreviate sections as “s” (one) or “ss” (several), without a full stop.") { several.isIn(target($0)) ? "ss " : "s " },
        CiteStyle("abbrev-stops", .warning, "Part I", Pattern(#"\b(?<target>(?:Pty|Ltd|Co|Inc|No|Nos|eg|ie|cf|vol|Vol|ch|pt|div|sch|reg|cl|art|ed|eds|edn|trans|Dr|Mr|Mrs|Ms|Messrs|Prof|Jr|Sr|Snr|Jnr)\.)(?=[\s,;)])"#), saying: { "“\(target($0).dropLast())” takes no full stop (AGLC4 abbreviations are unpunctuated)." }) { String(target($0).dropLast()) },
        CiteStyle("latin-abbrev", .error, "Part I", Pattern(#"\b(?<target>e\.g\.|i\.e\.|viz\.|et\. al\.?)"#), saying: { "Write “\(latin(target($0)))” without full stops." }) { latin(target($0)) },
        CiteStyle("not-aglc", .error, "r 1.4", Pattern(#"\b(?<target>supra|infra|op\.? cit\.?|loc\.? cit\.?|[Ii]d\.)(?=[\s,.]|$)"#), saying: { "“\(target($0))” is not used in AGLC4. Use “Ibid” for the preceding footnote, or a short reference with “(n X)”." }),
    ]
    private static let several = Pattern(#"s(?:ections|s\.)|^[Ss]ections|^[Ss]ecs"#)

    private static let dates = [
        CiteStyle("date-ordinal", .error, "Part I", Pattern(#"\b(?<target>(\d{1,2})(?:st|nd|rd|th))(?=\s(?:of\s)?\#(month))"#), "Dates are written “1 January 2020”, without ordinals.") { $0[2]! },
        CiteStyle("date-order", .error, "Part I", Pattern(#"\b(?<target>(\#(month))\s(\d{1,2}),?\s(\d{4}))\b"#), "Dates are written day month year: “1 January 2020”.") { "\($0[3]!) \($0[2]!) \($0[4]!)" },
        CiteStyle("month-abbrev", .error, "Part I", Pattern(#"\b\d{1,2}\s(?<target>(Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sept?|Oct|Nov|Dec)\.?)(?=\s\d{4})"#), "Write months in full.") { m in CiteData.months.first { $0.hasPrefix(m[2]!.prefix(3)) } ?? m[2]! },
        CiteStyle("bare-url", .error, "ch 7", Pattern(#"(?:^|[^<(\w])(?<target>https?:\/\/[^\s<>]+?)(?=[.,;]?(?:\s|$))"#), "Put URLs in angle brackets: <https://…>.") { "<\(target($0))>" },
        CiteStyle("double-space", .warning, nil, Pattern(#"\S(?<target> {2,})(?=\S)"#), "Use a single space.") { _ in " " },
        // Not the spaces of ". . .".
        CiteStyle("space-before-punct", .warning, nil, Pattern(#"[^\s.](?<target> +)(?=[,;.](?:\s|$))(?![,;.]\s\.)"#), "No space before punctuation.") { _ in "" },
        CiteStyle("jurisdiction-dots", .error, "r 3.1.3", Pattern(#"\((?<target>N\.S\.W\.|W\.A\.|S\.A\.|N\.T\.|A\.C\.T\.|Qld\.|Vic\.|Tas\.|C'th|Cwlth)\)"#), "Abbreviate jurisdictions without full stops: (NSW), (Cth), (Vic) ….") { target($0).hasPrefix("C") ? "Cth" : target($0).replacingOccurrences(of: ".", with: "") },
    ]
}
