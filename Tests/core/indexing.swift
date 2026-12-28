import Foundation

private func facts(_ s: String) -> NoteFacts { NoteFacts(Array(s.utf16)) }

func testFacts() {
    let p = facts("""
    ---
    title: "Contract: an outline" # comment
    tags: [law, "#Law/Contract", 'a, b']
    count: 12
    done: true
    due: 2026-12-28
    code: "12"
    link: https://a.b/c#d
    people:
      - Ann
      - "Bo #1"
    empty:
    note: |
      one
      two
    # skipped
    nested:
      a: 1
    ---
    text
    """).properties
    let want: [(String, Property.Value)] = [
        ("title", .text("Contract: an outline")), ("tags", .list(["law", "#Law/Contract", "a, b"])), ("count", .number(12)),
        ("done", .checkbox(true)), ("due", .date("2026-12-28")), ("code", .text("12")), ("link", .text("https://a.b/c#d")),
        ("people", .list(["Ann", "Bo #1"])), ("empty", .empty), ("note", .text("one\ntwo")), ("nested", .text("a: 1")),
    ]
    check(p == want.map { Property(name: $0.0, value: $0.1) }, "properties: \(p)")

    let f = facts("---\ntags: one two\n---\n# A **bold** #Tag ##\n```\n# no #no [[no]]\n```\n- [ ] do #two (#three/x) [[N#H|l]]\n  - [/] half\n1. [-] off\n- [a](b)\n`#no` a#no #12 #1a ![[p.pdf#page=2]] \\#no #é")
    check(f.headings == [.init(level: 1, text: "A bold #Tag", line: 3)], "headings: \(f.headings)")
    check(f.tags == ["one", "two", "Tag", "three/x", "1a", "é"], "tags: \(f.tags)")
    check(f.tasks == [.init(mark: " ", text: "do #two (#three/x) [[N#H|l]]", line: 7, indent: 0), .init(mark: "/", text: "half", line: 8, indent: 2),
                      .init(mark: "-", text: "off", line: 9, indent: 0)], "tasks: \(f.tasks)")
    check(f.links == [.init(name: "N", heading: "H", line: 7, isEmbed: false), .init(name: "b", heading: nil, line: 10, isEmbed: false), .init(name: "p.pdf", heading: "page=2", line: 11, isEmbed: true)], "links: \(f.links)")
    for odd in ["", "---\n---", "---\n:\n: a\n\"\n'a\n[\n-\nk: [\nk: \"\nk: '\n---", "# ", "- [ ] ", "- [x]", "#"] { _ = facts(odd) }
}

private func index(_ files: [String: String]) -> NoteIndex {
    let notes = files.map { IndexedNote(path: $0, facts: facts($1), text: SearchText($1), fingerprint: nil) }
    return NoteIndex(paths: files.keys.sorted(), notes: Dictionary(uniqueKeysWithValues: notes.map { ($0.path, $0) }), old: NoteIndex())
}

func testSearch() {
    let i = index(["Garden.md": "Roses\r\nand Café\n[[Tools]] #Out", "Sub/Tools.md": "a\n# Garden tools\nspade well-known #out/shed", "Z.md": "the garden wall [[None]] [[Garden]]\n![[Tools.md]]"])
    func notes(_ q: String) -> [String] { i.search(q).map(\.note) }
    check(notes("gard") == ["Garden.md", "Sub/Tools.md", "Z.md"], "title, then heading, then text: \(notes("gard"))")
    check(i.search("garden tools").first == .init(note: "Sub/Tools.md", line: 1, score: 180, kind: .heading("Garden tools")), "goes to the heading: \(i.search("garden tools"))")
    check(i.search("cafe").first?.line == 1 && notes("CAFÉ") == ["Garden.md"], "accents, capitals and lines")
    check(notes("arden").isEmpty && notes("ose").isEmpty, "words match from their start")
    check(notes("garden -wall") == ["Garden.md", "Sub/Tools.md"] && notes("\"garden wall\"") == ["Z.md"] && notes("\"garden wa") == ["Z.md"], "phrases and exclusions")
    check(notes("garden spade roses").isEmpty && notes("").isEmpty && notes("-a").isEmpty && notes("\"").isEmpty, "all words, and nothing for nothing")
    check(i.search("wall")[0].kind == .text && i.search("tools")[0].kind == .title, "says where it was found")
    check(i.linkName(to: "Sub/Tools.md", from: "Z.md") == "Tools" && index(["A.md": "", "x/A.md": "", "b#.md": ""]).linkName(to: "x/A.md", from: "A.md") == "x/A" && index(["b#.md": ""]).linkName(to: "b#.md", from: "") == nil, "names for links")
    check(notes("well-known") == ["Sub/Tools.md"], "hyphens")
    check(i.backlinks(to: "Sub/Tools.md") == [.init(note: "Garden.md", line: 2), .init(note: "Z.md", line: 1)], "backlinks: \(i.backlinks(to: "Sub/Tools.md"))")
    check(i.links(from: "Z.md").map(\.target) == [nil, "Garden.md", "Sub/Tools.md"], "links out")
    check(i.tags().map(\.name) == ["Out", "out/shed"] && i.notes(tagged: "OUT") == ["Garden.md", "Sub/Tools.md"], "tags")
}

func testIndexer() throws {
    let fm = FileManager.default
    let root = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("index-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: root) }
    let words = ["contract", "garden", "tort", "statute", "roses", "equity", "spade", "court"]
    for d in 0..<50 { try fm.createDirectory(at: root.appendingPathComponent("f\(d)"), withIntermediateDirectories: true) }
    DispatchQueue.concurrentPerform(iterations: 5_000) { n in
        var text = "---\ntags: [t\(n % 40)]\n---\n# Note \(n)\n"
        for l in 0..<60 { text += "- [ ] \(words[(n + l) % 8]) and \(words[(n * l) % 8]) lead to [[Note \((n + l) % 5_000)]] today\n" }
        try! Data(text.utf8).write(to: root.appendingPathComponent("f\(n % 50)/Note \(n).md"))
    }
    let clock = ContinuousClock()
    var i = NoteIndex()
    let build = clock.measure { i = Indexer.update(i, root)! }
    check(i.notes.count == 5_000 && i.tasks().count == 300_000 && i.backlinks(to: "f7/Note 7.md").count == 59, "indexes everything: \(i.backlinks(to: "f7/Note 7.md").count)")
    let idle = clock.measure { check(Indexer.update(i, root) == nil, "nothing changed") }
    let one = root.appendingPathComponent("f1/Note 1.md"), kept = i.notes["f2/Note 2.md"]
    try Data("only zebra".utf8).write(to: one)
    try fm.moveItem(at: root.appendingPathComponent("f3/Note 3.md"), to: root.appendingPathComponent("f3/Moved.md"))
    try Data([0xFF, 0]).write(to: root.appendingPathComponent("bad.md"))
    let again = clock.measure { i = Indexer.update(i, root)! }
    check(i.search("zebra").map(\.note) == ["f1/Note 1.md"] && i.notes["f2/Note 2.md"] === kept, "reads only what changed")
    check(i.notes["f3/Note 3.md"] == nil && i.backlinks(to: "f3/Moved.md").isEmpty && i.notes["bad.md"]?.text == nil, "moved and unreadable notes")
    var found = 0
    let search = clock.measure { found = i.search("contract gard", limit: 9_999).count }
    print("index: 5000 notes in \(build), no change \(idle), one change \(again), search \(search) (\(found) found)")
    check(build < .seconds(8) && again < .seconds(2) && search < .milliseconds(300), "speed")
}
