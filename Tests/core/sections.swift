import Foundation

private func changed(_ s: String, _ change: Outline.Change, _ line: Int) -> (String, Int)? {
    Outline(Array(s.utf16)).edit(change, line: line).map { ((s as NSString).replacingCharacters(in: $0.range, with: $0.text), $0.line) }
}

func testOutline() {
    func same(_ a: (String, Int)?, _ b: (String, Int)?, _ what: String) { check(a?.0 == b?.0 && a?.1 == b?.1, "\(what): \(String(describing: a))") }
    let s = "# A\né😀\n## B\nb\n\n## C\nc\n### D\n# E\n"
    same(changed(s, .moveDown, 2), ("# A\né😀\n## C\nc\n### D\n\n## B\nb\n\n# E\n", 6), "down, past a section with its own")
    same(changed(s, .moveUp, 5), ("# A\né😀\n## C\nc\n### D\n\n## B\nb\n\n# E\n", 2), "up")
    same(changed(s, .moveDown, 0), ("# E\n\n# A\né😀\n## B\nb\n\n## C\nc\n### D\n", 2), "past the last")
    same(changed("# A\r\na\r\n# B\r\nb", .moveUp, 2), ("# B\r\nb\r\n\r\n# A\r\na", 0), "no line break at the end, Windows line ends")
    for (change, line) in [(Outline.Change.moveUp, 2), (.moveDown, 5), (.moveDown, 7), (.moveUp, 0), (.promote, 0), (.moveUp, 1), (.moveUp, 99)] {
        same(changed(s, change, line), nil, "\(change) \(line)")
    }
    same(changed(s, .demote, 5), ("# A\né😀\n## B\nb\n\n### C\nc\n#### D\n# E\n", 5), "takes those under it along")
    same(changed(s, .promote, 7), ("# A\né😀\n## B\nb\n\n## C\nc\n## D\n# E\n", 7), "promote")
    same(changed("# A\n###### B", .demote, 0), nil, "no level 7")
    same(changed("# A\n```\n# no\n```\n> # no\n# B", .moveDown, 0), ("# B\n\n# A\n```\n# no\n```\n> # no", 2), "code and quotes are not sections")

    let suite = "ragstone-test-\(UUID().uuidString)", defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let pins = Pins(defaults)
    pins.use(folder: "/a")
    for path in ["x/A.md", "B.md", "C.md", "B.md"] { pins.toggle(path) }
    pins.apply(Move(old: "x", new: "y"))
    pins.use(folder: "/b")
    check(pins.paths.isEmpty, "each folder has its own pins")
    let again = Pins(defaults)
    again.use(folder: "/a")
    check(again.paths == ["y/A.md", "C.md"], "pins are kept and follow renames: \(again.paths)")
}
