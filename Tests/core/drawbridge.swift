import Foundation

func testDrawbridgeParts() {
    // Matching names
    let s = { WordMatch.score($0, $1) }
    check(s("gp", "Garden plan") != nil && s("gar pl", "Garden plan") != nil && s("PLAN", "Garden plan")! > s("gp", "Garden plan")!, "words and initials")
    check(s("gn", "Garden plan") == nil && s("pg", "Garden plan") == nil && s("", "a") == nil && s("-", "a-b") == nil && s("x", "") == nil, "not just any letters")
    check(s("cafe", "Café") != nil && s("tnt", "Toggle New Tab") != nil && s("newt", "New Tab") != nil, "accents, and jumps between words")
    _ = s(String(repeating: "a ", count: 500), String(repeating: "a ", count: 500))

    // Excerpts
    let e = Excerpt(line: 1, of: "x\n- A **Garden** [[N|gate]] for gardens", for: SearchQuery("gard"))
    check(e.text == "A Garden gate for gardens" && e.hits == [NSRange(location: 2, length: 4), NSRange(location: 18, length: 4)], "\(e)")
    let long = Excerpt(line: 0, of: String(repeating: "word ", count: 100) + "café " + String(repeating: "tail ", count: 100), for: SearchQuery("cafe"))
    check(long.text.hasPrefix("…word") && long.text.hasSuffix("…") && long.text.utf16.count <= 162 && long.hits.count == 1, "far along a line: \(long)")
    check(Excerpt(line: 9, of: "a", for: SearchQuery("a")).text.isEmpty, "a line that has gone")

    // Usage
    let suite = "ragstone-test-\(UUID().uuidString)", defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let now = Date(), usage = Usage(defaults)
    usage.use(folder: "/a")
    usage.record(.note, "x/Old.md", now: now - 86_400 * 14)
    for _ in 0..<3 { usage.record(.note, "B.md", now: now) }
    usage.record(.command, "app:save", now: now)
    check(usage.score(.note, "B.md", now: now) == 10 && usage.score(.note, "x/Old.md", now: now) == 1.25 && usage.recent(.note) == ["B.md", "x/Old.md"], "fades")
    usage.apply(Move(old: "x", new: "y"))
    let again = Usage(defaults)
    check(again.recent(.note) == ["B.md", "y/Old.md"], "saved, and follows renames")
    again.use(folder: "/b")
    check(again.recent(.note).isEmpty && again.recent(.command) == ["app:save"], "other folders have their own")
    again.record(.note, "C.md", now: now)
    again.use(folder: "/a")
    check(again.recent(.note) == ["B.md", "y/Old.md"], "kept while another folder is open")
    again.forget(folder: "/b")
    again.use(folder: "/b")
    check(again.recent(.note).isEmpty, "forgotten when asked")
    defaults.set(["note": ["a": [Double.nan, 1], "b": [1]], "command": 3], forKey: "usage")
    check(Usage(defaults).recent(.note).isEmpty, "damaged settings")
}
