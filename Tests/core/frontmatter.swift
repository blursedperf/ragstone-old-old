import Foundation

func testProperties() {
    let block = PropertyBlock(["# about", "title: Torts # short", "tags:", "  - law", "  # kept", "  - uni", "", "due: 2026-12-28", "links: [a, \"b, c\"]", "\"odd: name\": 5", "map:", "  x: 1", "done: false"])
    check(block.isPlain && block.entries.map(\.property.name) == ["title", "tags", "due", "links", "odd: name", "map", "done"], "reads: \(block.entries.map(\.property))")
    check(block.entries.map(\.isSimple) == [true, true, true, true, true, false, true] && block.entry("tags")?.lines == 2..<6, "what can be typed in: \(block.entry("tags")!.lines)")
    func line(_ b: PropertyBlock, _ n: Int) -> String { b.lines[n] }
    check(line(block.setting("title", to: .text("A: b")), 1) == "title: \"A: b\" # short", "keeps a comment: \(line(block.setting("title", to: .text("A: b")), 1))")
    check(line(block.setting("title", to: .empty), 1) == "title: # short", "empties")
    let tags = block.setting("tags", to: .list(["uni", "[[Note]]"]))
    check(Array(tags.lines[2..<6]) == ["tags:", "  # kept", "  - uni", "  - \"[[Note]]\""] && tags.entry("tags")?.property.value == .list(["uni", "[[Note]]"]), "a list line by line: \(tags.lines)")
    check(block.setting("tags", to: .list([])).entry("tags")?.property.value == .list([]) && block.setting("tags", to: .list([])).lines[2] == "tags: []", "an empty list")
    check(line(block.setting("links", to: .list(["a", "d", "e, f"])), 8) == "links: [a, d, \"e, f\"]", "a list on one line stays there")
    check(block.setting("new", to: .list(["x"])).lines.suffix(2) == ["new:", "  - x"], "a new one goes last")
    check(line(block.renaming("odd: name", to: "even")!, 9) == "even: 5" && block.renaming("title", to: "due") == nil && line(block.renaming("title", to: "a: b")!, 1) == "\"a: b\": Torts # short", "renames: \(line(block.renaming("odd: name", to: "even")!, 9))")
    check(block.removing("tags").lines.count == block.lines.count - 4 && block.removing("tags").entries.count == 6, "removes")
    for bad in [["just text"], ["a: 1", "a: 2"], ["a: \"open"], ["a: [1, 2"], ["- a"]] { check(!PropertyBlock(bad).isPlain, "shown as written: \(bad)") }
    check(PropertyBlock([]).isPlain && PropertyBlock([]).setting("a", to: .number(2)).lines == ["a: 2"], "from nothing")
    // Whatever is typed as text is read back as that text.
    for s in ["true", "5", "2026-01-01", "a # b", "a: b", "- x", "it's", "say \"hi\"", "back\\slash", "\\\"", "[x]", "#tag", "null", "x:", "a'b\"c", "https://a.b/c", "é, 日本"] {
        let read = PropertyBlock([]).setting("k", to: .text(s)).entry("k")?.property.value
        check(read == .text(s), "\(s) comes back: \(String(describing: read)) from \(PropertyBlock([]).setting("k", to: .text(s)).lines)")
        let list = PropertyBlock(["k: [z]"]).setting("k", to: .list([s, "z"]))
        check(list.isPlain && list.entry("k")?.property.value == .list([s, "z"]), "and in a list: \(list.lines)")
    }

    // Kinds
    check(PropertyKind.list.converted(.text("a, b")) == .list(["a", "b"]) && PropertyKind.text.converted(.list(["a", "b"])) == .text("a, b") && PropertyKind.number.converted(.text("4")) == .number(4) && PropertyKind.number.converted(.text("x")) == .empty, "changes kind")
    let today = Day("2026-12-28")!
    let days = ["2026-01-05", "5/1/2027", "5 Jan 27", "5 january", "tomorrow"].map { PropertyKind.date.read($0, today: today) }
    check(days == [.date("2026-01-05"), .date("2027-01-05"), .date("2027-01-05"), .date("2026-01-05"), .date("2026-12-29")] && PropertyKind.date.read("31/2/2026", today: today) == nil && PropertyKind.date.read("soon", today: today) == nil, "dates: \(days)")
    check(PropertyKind.guess("Due date") == .date && PropertyKind.guess("tags") == .list && PropertyKind.guess("week") == .number && PropertyKind.guess("is_draft") == .checkbox && PropertyKind.guess("court") == .text, "guesses")
    check(Property.Value.number(3).typed == "3" && Property.Value.number(2.5).typed == "2.5", "numbers")
}
