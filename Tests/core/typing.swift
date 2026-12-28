import Foundation

func testLineTools() {
    func newline(_ line: String, _ caret: Int? = nil, kind: LineKind? = nil) -> LineTools.Newline? {
        LineTools.newline(in: Array(line.utf16), at: caret ?? line.utf16.count, kind: kind)
    }
    check(newline("- one") == .goOn("- ") && newline("9. nine") == .goOn("10. ") && newline("  - [x] done") == .goOn("  - [ ] "), "Return goes on with a list")
    check(newline("> said") == .goOn("> ") && newline("- ") == .endList(length: 2), "and with a quote, and ends an empty item")
    check(newline("plain") == nil && newline("- one", 0) == nil && newline("- one", kind: .code) == nil, "and is only a line break elsewhere")

    check(LineTools.toggleTask("Read") == "- [ ] Read" && LineTools.toggleTask("  - Read") == "  - [ ] Read" && LineTools.toggleTask("## Read") == "- [ ] Read", "makes a task")
    check(LineTools.toggleTask("- [ ] Read").hasPrefix("- [x] Read") && LineTools.toggleTask("- [x] Read") == "- [ ] Read" && LineTools.toggleTask("") == "- [ ] ", "checks it off and opens it")
    var line = "Title", seen: [String] = []
    for _ in 0..<4 { line = LineTools.nextHeading(line); seen.append(line) }
    check(seen == ["# Title", "## Title", "### Title", "Title"], "goes round the headings: \(seen)")
    check(LineTools.outdent(LineTools.indent("- a")) == "- a" && LineTools.outdent("      - a") == "  - a" && LineTools.outdent("- a") == "- a", "indents")

    let a = URL(fileURLWithPath: "/a"), b = URL(fileURLWithPath: "/b"), c = URL(fileURLWithPath: "/c")
    var history = History()
    check(!history.canGoBack && history.go(back: true) == nil, "nowhere to go back to")
    [a, b, b, c].forEach { history.visit($0) }
    check(history.go(back: true) == b && history.go(back: true) == a && !history.canGoBack && history.go(back: false) == b, "back and forward")
    history.visit(a)
    check(!history.canGoForward && history.go(back: true) == b, "going somewhere new forgets what was ahead")
    history.update { $0 == b ? nil : $0 }
    check(!history.canGoBack && !history.canGoForward, "files that have gone are forgotten")
}
