import Foundation

/// The name of a case, and how its parties are written (r 2.1).
extension CiteParts {
    private struct PartyRule {
        var pattern: Pattern, rule: String, message: String, ref: String, new: (Pattern.Match) -> String

        init(_ pattern: String, _ rule: String, _ ref: String, _ message: String, _ new: @escaping (Pattern.Match) -> String) {
            (self.pattern, self.rule, self.ref, self.message, self.new) = (Pattern(pattern), rule, ref, message, new)
        }
    }

    private static let partyRules = [
        PartyRule(#"\((No|Nos) (\d+(?: and \d+)?)\)"#, "case-number", "r 2.1.13", "The number of a decision goes in square brackets: “[No 2]”.") { "[\($0[1]!) \($0[2]!)]" },
        PartyRule(#"^(Regina|Rex)(?=\sv\s)|^(The Queen|The King)(?=\sv\s)"#, "case-crown", "r 2.1.4", "When the Crown is the first party, write “R”.") { _ in "R" },
        PartyRule(#"\s(?:&|and) (?:Anor|Ors|Another|Others)\b"#, "case-others", "r 2.1.1", "Cite only the first plaintiff and first defendant: omit “& Anor” and “& Ors”.") { _ in "" },
        PartyRule(#"\bProprietary Limited\b|\bPty\.? Limited\b|\bProprietary Ltd\b"#, "case-company", "r 2.1.2", "Abbreviate corporate status: “Pty Ltd”.") { _ in "Pty Ltd" },
        PartyRule(#"\bLimited\b"#, "case-company", "r 2.1.2", "Abbreviate “Limited” to “Ltd”.") { _ in "Ltd" },
        PartyRule(#"\bIncorporated\b"#, "case-company", "r 2.1.2", "Abbreviate “Incorporated” to “Inc”.") { _ in "Inc" },
        PartyRule(#"\bCompany(?=\s(?:Pty|Ltd|Inc)\b|\sv\s|$)"#, "case-company", "r 2.1.2", "Abbreviate “Company” to “Co”.") { _ in "Co" },
        PartyRule(#"\(in (?:liquidation|provisional liquidation)\)"#, "case-company", "r 2.1.2", "Abbreviate “(in liquidation)” to “(in liq)”.") { $0.text.contains("provisional") ? "(in prov liq)" : "(in liq)" },
        PartyRule(#"\b(?:The )?Commonwealth of Australia\b"#, "case-state", "r 2.1.3", "Write the Commonwealth as “Commonwealth”.") { _ in "Commonwealth" },
        PartyRule(#"\b(?:The )?State of (?=New South Wales|Victoria|Queensland|Western Australia|South Australia|Tasmania)"#, "case-state", "r 2.1.3", "Write only the name of the State: “New South Wales”, not “State of New South Wales”.") { _ in "" },
        PartyRule(#"\bAttorney-General\b"#, "case-officer", "r 2.1.7", "In citations an Attorney-General is “A-G”, followed by the jurisdiction: “A-G (Cth)”.") { _ in "A-G" },
        PartyRule(#"\bDirector of Public Prosecutions\b"#, "case-officer", "r 2.1.7", "In citations a Director of Public Prosecutions is “DPP”, followed by the jurisdiction: “DPP (Vic)”.") { _ in "DPP" },
        PartyRule(#"^In re\b|^In the matter of\b"#, "case-re", "r 2.1.8", "Shorten “In re” and “In the matter of” to “Re”.") { _ in "Re" },
        PartyRule(#"\bex parte\b|\bEx Parte\b|\bEx p\b"#, "case-ex-parte", "r 2.1.9", "Write “Ex parte” (not abbreviated; “parte” in lower case).") { _ in "Ex parte" },
    ]
    private static let versus = Pattern(#"\s(vs\.?|v\.|versus)\s"#)

    /// Left out when the sentence has it (r 2.1.15).
    static let caseName = CiteElement("name", "Case name", "Party v Party, in italics (AGLC4 r 2.1)", "*${Party v Party}*",
                                      #"(?:\#(italic)|(?:Re\s|[A-Z][^;*_\n]*?\sv\s)[^;*_\n]*?(?=\s[[(]\d{4}[\])]))"#, optional: true) { m, _ in
        var out: [CiteIssue] = []
        if !m.isItalic { out.append(m.flag("case-italics", .error, "Case names are italicised.", "r 2.1.1", put: "*\(m.text.trimmed)*", label: "Italicise case name")) }
        let name = plain(m.text), start = m.from + (m.text as NSString).range(of: name).location
        var told: Set<String> = []
        // One for each rule, so that no two fixes are for the same words.
        for rule in partyRules where !told.contains(rule.rule) {
            guard let x = rule.pattern.first(name) else { continue }
            told.insert(rule.rule)
            out.append(m.flag(rule.rule, .error, rule.message, rule.ref, at: start + x.from..<start + x.to, put: rule.new(x)))
        }
        if let v = versus.first(m.text)?.range(1) {
            out.append(m.flag("case-v", .error, "Separate the parties with “v” (no full stop).", "r 2.1.11", at: m.from + v.lowerBound..<m.from + v.upperBound, put: "v"))
        }
        return out
    }
}
