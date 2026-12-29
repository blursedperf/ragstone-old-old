import Foundation

/// Something in a footnote that is not as the AGLC has it. Offsets are in UTF-16 units.
struct CiteIssue: Equatable {
    enum Severity: String { case error, warning, info }

    struct Fix: Equatable {
        var range: Range<Int>
        var text: String
        var label: String?
    }

    /// A name for the rule that stays the same, by which it can be turned off.
    var rule: String
    var severity: Severity
    var range: Range<Int>
    var message: String
    /// The AGLC's own rule or chapter.
    var ref: String?
    var fix: Fix?

    init(_ rule: String, _ severity: Severity, _ range: Range<Int>, _ message: String, _ ref: String? = nil, fix: Fix? = nil) {
        (self.rule, self.severity, self.range, self.message, self.ref, self.fix) = (rule, severity, range, message, ref, fix)
    }

    func moved(by n: Int) -> CiteIssue {
        var issue = self
        issue.range = range.lowerBound + n..<range.upperBound + n
        issue.fix = fix.map { Fix(range: $0.range.lowerBound + n..<$0.range.upperBound + n, text: $0.text, label: $0.label) }
        return issue
    }

    /// The text with the issues that have a fix put right, from the last to the first. One that overlaps another is left.
    static func fixing(_ text: String, _ issues: [CiteIssue]) -> (text: String, count: Int) {
        let edits = edits(issues)
        return (String(decoding: TextEdit.apply(edits, to: Array(text.utf16)), as: UTF16.self), edits.count)
    }

    /// The changes that put them right, in order.
    static func edits(_ issues: [CiteIssue]) -> [TextEdit] {
        let fixes = issues.compactMap(\.fix).enumerated().sorted {
            ($1.element.range.lowerBound, $1.element.range.upperBound, $0.offset) < ($0.element.range.lowerBound, $0.element.range.upperBound, $1.offset)
        }.map(\.element)
        var last = Int.max, edits: [TextEdit] = []
        for fix in fixes where fix.range.upperBound <= last {
            edits.append(TextEdit(range: NSRange(fix.range), text: fix.text))
            last = fix.range.lowerBound
        }
        return edits.reversed()
    }
}
