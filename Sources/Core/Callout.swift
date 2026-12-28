/// A quote that begins with a kind in brackets, such as "> [!tip] Water early".
enum Callout: String, CaseIterable {
    case note, tip, question, warning, danger, example, quote

    /// Other names in use for the same thing. One that is not known is a note.
    init(_ name: String) {
        self = switch name.lowercased() {
        case "tip", "hint", "important", "success", "check", "done": .tip
        case "question", "help", "faq": .question
        case "warning", "caution", "attention": .warning
        case "danger", "error", "bug", "failure", "fail", "missing": .danger
        case "example": .example
        case "quote", "cite": .quote
        default: .note
        }
    }

    /// Reads "[!note] " at `lo`, with the space after it, and the + or - some apps fold it with.
    static func parse(_ u: [UInt16], _ lo: Int, _ hi: Int) -> (kind: Callout, length: Int)? {
        guard lo + 3 < hi, u[lo] == U.lbracket, u[lo + 1] == U.bang,
              let end = u[lo..<min(hi, lo + 30)].firstIndex(of: U.rbracket), end > lo + 2,
              u[(lo + 2)..<end].allSatisfy({ U.isWord($0) || $0 == U.dash }) else { return nil }
        var next = end + 1
        if next < hi, u[next] == U.plus || u[next] == U.dash { next += 1 }
        guard next == hi || U.isBlank(u[next]) else { return nil }
        while next < hi, U.isBlank(u[next]) { next += 1 }
        return (Callout(String(decoding: u[(lo + 2)..<end], as: UTF16.self)), next - lo)
    }
}
