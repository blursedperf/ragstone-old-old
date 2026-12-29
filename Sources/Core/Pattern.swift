import Foundation

/// A regular expression, written as Reedlight's are so that the two can be compared. Offsets are in UTF-16 units.
struct Pattern {
    struct Match {
        fileprivate let result: NSTextCheckingResult
        let source: NSString
        var from: Int { result.range.location }
        var to: Int { NSMaxRange(result.range) }
        var text: String { source.substring(with: result.range) }

        private func text(_ range: NSRange) -> String? { range.location == NSNotFound ? nil : source.substring(with: range) }
        /// What a group matched, by its number or name.
        subscript(_ group: Int) -> String? { text(result.range(at: group)) }
        subscript(_ name: String) -> String? { text(result.range(withName: name)) }
        func range(_ name: String) -> Range<Int>? { Range(result.range(withName: name)) }
        func range(_ group: Int) -> Range<Int>? { Range(result.range(at: group)) }
        var before: String { source.substring(to: from) }
        var after: String { source.substring(from: to) }
    }

    private let expression: NSRegularExpression

    /// Only for patterns written in the app itself, so one that can't be read is a mistake in it.
    init(_ source: String, ignoringCase: Bool = false, lines: Bool = false) {
        var options: NSRegularExpression.Options = ignoringCase ? .caseInsensitive : []
        if lines { options.insert(.anchorsMatchLines) }
        expression = try! NSRegularExpression(pattern: Self.translated(source, lines), options: options)
    }

    /// The few things that mean something else here than in JavaScript: a [ or & in a set, and $, which here would
    /// also match before a last line break.
    private static func translated(_ source: String, _ lines: Bool) -> String {
        var out = "", isSet = false, isEscaped = false
        for c in source.unicodeScalars {
            defer { isEscaped = c == "\\" && !isEscaped }
            if isEscaped { out.unicodeScalars.append(c); continue }
            switch c {
            case "[" where isSet: out += "\\["
            case "&" where isSet: out += "\\&"
            case "$" where !isSet && !lines: out += "\\z"
            default:
                if c == "[" { isSet = true } else if c == "]" { isSet = false }
                out.unicodeScalars.append(c)
            }
        }
        return out
    }

    private static let options: NSRegularExpression.MatchingOptions = [.withTransparentBounds, .withoutAnchoringBounds]

    /// A match that starts just there.
    func match(_ text: NSString, at start: Int) -> Match? {
        expression.firstMatch(in: text as String, options: Self.options.union(.anchored), range: NSRange(location: start, length: text.length - start)).map { Match(result: $0, source: text) }
    }

    func first(_ text: String) -> Match? { first(text as NSString, from: 0) }

    func first(_ text: NSString, from start: Int) -> Match? {
        expression.firstMatch(in: text as String, options: Self.options, range: NSRange(location: start, length: text.length - start)).map { Match(result: $0, source: text) }
    }

    func all(_ text: String) -> [Match] {
        let text = text as NSString
        return expression.matches(in: text as String, options: Self.options, range: NSRange(location: 0, length: text.length)).map { Match(result: $0, source: text) }
    }

    func isIn(_ text: String) -> Bool { first(text) != nil }

    func replacing(_ text: String, with new: (Match) -> String) -> String {
        var out = "", at = 0
        let whole = text as NSString
        for match in all(text) {
            out += whole.substring(with: NSRange(location: at, length: match.from - at)) + new(match)
            at = match.to
        }
        return out + whole.substring(from: at)
    }

    func removing(from text: String) -> String { replacing(text) { _ in "" } }

    /// The text between the matches.
    func split(_ text: String) -> [String] {
        var out: [String] = [], at = 0
        let whole = text as NSString
        for match in all(text) {
            out.append(whole.substring(with: NSRange(location: at, length: match.from - at)))
            at = match.to
        }
        return out + [whole.substring(from: at)]
    }

    /// Text to be matched as it is.
    static func plain(_ text: String) -> String { NSRegularExpression.escapedPattern(for: text) }
    static func any(_ texts: [String]) -> String { "(?:" + texts.map(plain).joined(separator: "|") + ")" }
}

extension String {
    /// A part of it, by UTF-16 offsets.
    func cut(_ range: Range<Int>) -> String { (self as NSString).substring(with: NSRange(range)) }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var length: Int { utf16.count }
}
