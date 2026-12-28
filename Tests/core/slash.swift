import Foundation

func testSlashMenu() {
    // Which marks the caret is beside
    func parts(_ s: String, _ at: Int, _ length: Int = 0) -> [Range<Int>] {
        let u = Array(s.utf16)
        return Reveal.parts(of: BlockParser.parse(u)[0], u, touching: NSRange(location: at, length: length)).sorted { $0.lowerBound < $1.lowerBound }
    }
    check(parts("a **b** c", 1) == [] && parts("a **b** c", 2) == [2..<7] && parts("a **b** c", 7) == [2..<7] && parts("a **b** c", 8) == [], "beside a word")
    check(parts("a **b** `c`", 0, 11) == [2..<7, 8..<11], "selected")
    check(parts("**a**==b==", 5) == [0..<5, 5..<10], "between two")
    check(parts("> # A", 4) == [2..<4] && parts("> # A", 1) == [0..<2], "quotes and headings")
    check(parts("- A", 2) == [] && parts("- A", 1) == [0..<1], "a bullet")

    // Callouts
    func callouts(_ s: String) -> [Callout?] { BlockParser.parse(Array(s.utf16)).map(\.shape.callout) }
    check(callouts("> [!tip] A\n> b\n\n> c") == [.tip, .tip, nil, nil], "a callout ends with its quote")
    check(callouts("> a\n> [!tip]") == [nil, nil] && callouts("> [!]") == [nil] && callouts("> [!a](b)") == [nil], "only at the start")
    check(callouts("> [!BUG]- x") == [.danger] && callouts("> [!made-up]") == [.note], "other names")
    check(shape("> [!tip]  A").calloutLength == 8, "its mark: \(shape("> [!tip]  A").calloutLength)")

    // The menu
    func query(_ s: String) -> String? { SlashMenu.query(in: s)?.text }
    check(query("/") == "" && query("a /tab") == "tab" && query("/table 4x5") == "table 4x5", "opens")
    check(query("and/or") == nil && query("a / b") == nil && query("`a /b") == nil && query("/usr/bin") == nil, "stays out of the way")
    let items = SlashMenu.items()
    check(Set(items.map(\.id)).count == items.count, "each once")
    check(SlashMenu.matches("quote").first?.id == "quote" && SlashMenu.matches("zzz").isEmpty && SlashMenu.matches("table 20x3").first?.kind == .table(columns: 12, rows: 3), "finds")
    func put(_ kind: SlashItem.Kind, _ line: String, _ after: String = "") -> String {
        let new = SlashMenu.applied(kind, to: line + "/x" + after, from: line.utf16.count, to: line.utf16.count + 2)
        return (new.line as NSString).replacingCharacters(in: NSRange(location: new.caret, length: 0), with: "|")
    }
    check(put(.line("# "), "- a ") == "# a|" && put(.line("- "), "  1. a ", " b") == "  - a | b", "lines: \(put(.line("- "), "  1. a ", " b"))")
    check(put(.line("> [!tip] "), "> [!note] a ") == "> [!tip] a|", "one callout to another: \(put(.line("> [!tip] "), "> [!note] a "))")
    check(put(.block("---\n"), "a ", " b") == "a\n\n---\n|\n\nb" && put(.inline("[[\(SlashMenu.caret)]]"), "a ") == "a [[|]]", "blocks")
    check(put(.table(columns: 1, rows: 1), "a ") == "a|", "tables go in after")
}
