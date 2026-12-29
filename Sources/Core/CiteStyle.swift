import Foundation

/// How a footnote is written, whatever it cites.
struct CiteStyle {
    /// The part of a match that is marked is its group named "target", or else all of it.
    fileprivate var rule: String, pattern: Pattern, severity: CiteIssue.Severity, ref: String?
    fileprivate var message: (Pattern.Match) -> String
    fileprivate var fix: ((Pattern.Match) -> String)?
    fileprivate var skips: (Pattern.Match) -> Bool = { _ in false }
    /// Titles are given as they were published.
    fileprivate var isOnlyOutsideTitles = false

    init(_ rule: String, _ severity: CiteIssue.Severity, _ ref: String?, _ pattern: Pattern, _ message: String, fix: ((Pattern.Match) -> String)? = nil) {
        self.init(rule, severity, ref, pattern, saying: { _ in message }, fix: fix)
    }

    init(_ rule: String, _ severity: CiteIssue.Severity, _ ref: String?, _ pattern: Pattern, saying message: @escaping (Pattern.Match) -> String, fix: ((Pattern.Match) -> String)? = nil) {
        (self.rule, self.severity, self.ref, self.pattern, self.message, self.fix) = (rule, severity, ref, pattern, message, fix)
    }

    func unless(_ skips: @escaping (Pattern.Match) -> Bool) -> CiteStyle { var new = self; new.skips = skips; return new }
    var outsideTitles: CiteStyle { var new = self; new.isOnlyOutsideTitles = true; return new }

    // MARK: Looking through a footnote

    private static let links = Pattern(#"<https?:\/\/[^>\s]*>?|`[^`]*`"#)
    private static let quotes = Pattern(#"(^|[\s(])['‘](.+?)['’](?=[\s,.;:)?!]|$)"#)
    private static let italics = Pattern(#"\*[^*\n]+\*|(?:^|[^\w])_[^_\n]+_(?!\w)"#)
    private static let endSpace = Pattern(#"\s+$"#)

    /// Without the rules that are turned off. Offsets are in `text`.
    static func check(_ text: String, without off: Set<String> = []) -> [CiteIssue] {
        let links = links.all(text).map { $0.from..<$0.to }
        let quoted = quotes.all(text).map { $0.from + $0[1]!.length..<$0.to }
        let titles = quoted + italics.all(text).map { $0.from + ($0.text.hasPrefix("*") || $0.text.hasPrefix("_") ? 0 : 1)..<$0.to }
        let end = endSpace.removing(from: text).length
        var out: [CiteIssue] = []
        for rule in rules where !off.contains(rule.rule) {
            for m in rule.pattern.all(text) where m.to > m.from {
                let range = m.range("target") ?? m.from..<m.to, start = range.lowerBound
                // Double quotation marks are right for a quotation inside another, and a last full stop ends the footnote.
                if links.contains(where: { $0.contains(start) }) || rule.skips(m)
                    || rule.rule == "double-quotes" && quoted.contains(where: { start > $0.lowerBound && start < $0.upperBound - 1 })
                    || rule.isOnlyOutsideTitles && titles.contains(where: { start > $0.lowerBound && start < $0.upperBound })
                    || rule.rule == "abbrev-stops" && range.upperBound >= end { continue }
                out.append(CiteIssue(rule.rule, rule.severity, range, rule.message(m), rule.ref, fix: rule.fix.map { .init(range: range, text: $0(m)) }))
            }
        }
        return out
    }

    // MARK: Spans

    /// The second number of a span with only the digits it needs: 121–127 is 121–7 (r 1.10.1). The last two stay
    /// together from 10 to 19, and so do those of a year (r 1.11.4). Nil if it is short enough.
    static func shortened(_ first: String, _ second: String) -> String? {
        guard first.count == second.count, let a = Int(first), let b = Int(second), b > a else { return nil }
        let x = Array(first), y = Array(second), isYear = x.count == 4 && (first.hasPrefix("20") || (1500..<2000).contains(a))
        if isYear, x[0...1] != y[0...1] { return nil }
        var keep = y.count
        while keep > 1, x[y.count - keep] == y[y.count - keep] { keep -= 1 }
        if keep < 2, y.count >= 2, y[y.count - 2] == "1" || isYear { keep = 2 }
        return keep < y.count ? String(y.suffix(keep)) : nil
    }

    /// 56–9 is 56 to 59.
    static func lengthened(_ first: String, _ second: String) -> String {
        second.count >= first.count ? second : first.prefix(first.count - second.count) + second
    }
}
