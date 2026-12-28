import Foundation

func testPropertyUse() {
    func row(_ path: String, _ properties: [String: DataValue]) -> DataRow {
        var row = DataRow(path)
        row.properties = properties
        return row
    }
    let rows = [row("B/One.md", ["court": .text("HL"), "year": .number(1932), "topics": .list([.text("duty"), .text("Duty")])]), row("A/One.md", ["court": .text("hl"), "year": .text("circa 1900")]),
                row("Two.md", ["court": .none, "year": .number(1990), "topics": .list([])]), row("Ten 10.md", ["court": .text("CA")]), row("Ten 9.md", ["court": .text("CA")])]
    let uses = PropertyUse.all(in: rows)
    check(uses == [PropertyUse(name: "court", count: 5, kind: .text), PropertyUse(name: "topics", count: 2, kind: .list), PropertyUse(name: "year", count: 3, kind: .number)], "properties: \(uses)")
    check(PropertyUse.all(in: [row("a.md", ["x": .none])]).first?.kind == nil, "empty everywhere has no kind")
    func paths(_ value: String?, _ name: String) -> [String] { PropertyUse.notes(with: value, of: name, in: rows).map(\.path) }
    check(paths("HL", "court") == ["A/One.md", "B/One.md"] && paths("CA", "court") == ["Ten 9.md", "Ten 10.md"], "in any case, in order: \(paths("HL", "court")) \(paths("CA", "court"))")
    check(paths("duty", "topics") == ["B/One.md"] && paths(nil, "topics") == ["Two.md"] && paths(nil, "court") == ["Two.md"], "items of lists, and nothing")

    // Read back from its file, even with quotes in the name.
    for name in ["court", "a \"b\" \\ c"] {
        let made = Database(groupedBy: name)
        guard let read = try? Database(made.text) else { check(false, "reads \(made.text)"); continue }
        let view = read.views[0], rows = [row("a.md", [name: .text("x")]), row("b.md", ["other": .text("x")])]
        let result = DatabaseResult(read, view, rows)
        check(read == made && view.group == .init(property: "note." + name) && view.columns == ["file.name", "note." + name, "file.folder"] && result.problem == nil && result.total == 1, "a database of \(name): \(made.text)")
    }
    let many = (0..<10_000).map { row("Many/\($0).md", ["court": .text("C\($0 % 40)"), "year": .number(Double($0 % 100)), "topics": .list([.text("a"), .text("t\($0 % 9)")]), "read": .flag($0 % 2 == 0), "due": .text("2026-01-0\($0 % 9 + 1)")]) }
    let time = ContinuousClock().measure { _ = PropertyUse.all(in: many) }
    print("properties of 10,000 notes in \(time)")
    check(time < .seconds(1), "quick enough")
}
