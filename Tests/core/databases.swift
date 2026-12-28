import Foundation

private func row(_ path: String, _ properties: [String: DataValue] = [:], tags: [String] = [], links: [String] = []) -> DataRow {
    var row = DataRow(path)
    (row.properties, row.tags, row.links, row.size) = (properties, tags, links, 2048)
    return row
}

private let cases = [
    row("Torts/Donoghue v Stevenson.md", ["court": .text("HL"), "year": .number(1932), "topics": .list([.text("duty"), .text("neighbour")]), "done": .flag(true)], tags: ["case"], links: ["Torts/Duty"]),
    row("Torts/Wagon Mound.md", ["court": .text("PC"), "year": .number(1961), "topics": .list([.text("[[Remoteness]]")]), "due": .text("2026-03-01")], tags: ["case"]),
    row("Torts/Caparo.md", ["court": .text("HL"), "year": .number(1990), "topics": .list([.text("duty")])], tags: ["case/uk"]),
    row("Contract/Carlill.md", ["court": .text("CA"), "year": .number(1893), "topics": .list([])]),
    row("Inbox.md"),
]

func testYaml() {
    func read(_ s: String) -> Yaml? { try? YamlReader.read(s) }
    let text = """
    # Cases
    filters:
      and:
        - file.inFolder("Torts")
        - or: [a == 1, 'b # c']
    views:
    - type: table
      name: "Cases: all"   # mine
      order: [file.name, note.court]
      columnSize: {note.court: 120, "x y": 5}
      sort:
        - property: note.year
          direction: DESC
      note: |
        two
          lines
      other: >-
        joined
        up
      long: one
        two
      nothing:
    count: 12
    """
    guard let map = read(text)?.map, let view = map["views"]?.items.first?.map else { return check(false, "reads a file") }
    check(map["filters"]?.map?["and"]?.items == [.text("file.inFolder(\"Torts\")"), .map({ var m = YamlMap(); m["or"] = .list([.text("a == 1"), .text("b # c")]); return m }())], "maps in lists: \(map)")
    check(view["name"] == .text("Cases: all") && view["order"]?.items.count == 2 && view["columnSize"]?.map?["note.court"]?.number == 120, "short forms and quotes: \(view)")
    check(view["sort"]?.items.first?.map?["direction"] == .text("DESC") && view["note"] == .text("two\n  lines\n") && view["other"] == .text("joined up") && view["long"] == .text("one two"), "lists, and text on lines: \(view)")
    check(view["nothing"] == .null && map["count"]?.number == 12, "nothing, and numbers")
    check(read(Yaml.map(map).written) == .map(map), "writes what it read: \(Yaml.map(map).written)")
    for odd in ["", " x ", "yes: no", "- a", "true", "12", "2026-12-28", "007", "#x", "it's \"so\"", "two\nlines", "tab\there", "!x", "a #b", "\\n", "é 日本", "null", "[a]", "a:"] {
        var map = YamlMap()
        map["key"] = .text(odd)
        map[odd.isEmpty ? "e" : odd] = .list([.text(odd), .list([.text(odd)])])
        check(read(Yaml.map(map).written) == .map(map), "keeps “\(odd)”: \(Yaml.map(map).written)")
    }
    check(read("a: 007\nb: 1.50").map { $0.written } == "a: 007\nb: 1.50\n", "numbers stay as they were written")
    for bad in ["a: &x 1\nb: *x", "a: !!python/object x", "a: 1\na: 2", "a: [1, 2", "a: \"b", "a:\n\tb: 1", "a: 1\n   b: 2", "a: {b: 1", "just: fine\nnot fine", String(repeating: "[", count: 5000), String(repeating: "- ", count: 5000) + "a"] {
        check(read(bad) == nil, "refuses \(bad.prefix(30))")
    }
    check(read("") == .null && read("# nothing\n---\n") == .null && read("---\na: 1\n...\n")?.map?["a"]?.number == 1, "an empty file, and markers")
}

func testExpressions() {
    func holds(_ s: String, _ n: Int = 0, _ formulas: [String: String] = [:]) -> Bool? { try? ExpressionRun(cases[n], formulas: formulas).holds(s) }
    func value(_ s: String, _ n: Int = 0, _ formulas: [String: String] = [:]) -> DataValue? { try? ExpressionRun(cases[n], formulas: formulas).value(s) }
    for yes in ["court == \"HL\"", "court == 'hl'", "note.year >= 1932 && year < 1933", "topics.contains(\"duty\")", "file.inFolder(\"torts/\") && file.hasTag(\"#case\")", "missing.isEmpty()",
                "file.hasLink(\"Duty\")", "!(year > 2000) || court == 1", "topics.length == 2", "file.name.startsWith(\"don\")", "file.hasProperty(\"done\") && done", "note[\"court\"].lower() == \"hl\"",
                "topics[0] == 'duty'", "1 + 2 * 3 == 7 && (1 + 2) * 3 == 9", "-year < 0", "if(done, 'a', 'b') == 'a'", "max(1, 5, 3) == 5", "date('2026-01-31') + '1 month' == date('2026-02-28')",
                "date('2026-03-01').month == 3", "topics == ['Duty', 'neighbour']", "file.size == 2048", "note.missing != 3", "'10' > '9'", "'[[Torts/Duty]]' == 'duty'", "'[[Torts/Duty]]' != '[[Contract/Duty]]'", "'a/b' != 'b'", "'Week 10' > 'Week 2'"] {
        check(holds(yes) == true, "holds: \(yes): \(String(describing: value(yes)))")
    }
    for no in ["missing > 3", "missing < 3", "topics.contains(\"dut\")", "file.inFolder(\"Tort\")", "file.hasTag(\"cas\")", "missing + 1", "year / 0"] { check(holds(no) == false, "does not hold: \(no)") }
    check(holds("topics.contains('Remoteness')", 1) == true && holds("file.hasTag('case')", 2) == true, "links by name, and tags inside tags")
    check(holds("due < today() + '1000y' && due > date('2026-02-28')", 1) == true && holds("due == '2026-03-01'", 1) == true, "dates")
    check(value("court + ' ' + year") == .text("HL 1932") && value("missing + 'x'") == .text("x") && value("year.toFixed(2)") == .text("1932.00") && value("(7 / 3).round(2)") == .number(2.33), "sums and text")
    check(value("formula.age * 2", 0, ["age": "2026 - year"]) == .number(188), "formulas")
    for bad in ["court ==", "(a", "a b", "'x", "a # b", "a.", "nope()", "formula.none", "court.wrong", "file.nope()", String(repeating: "(", count: 900) + "1", String(repeating: "!", count: 9000) + "1", String(repeating: "a.", count: 300) + "a"] {
        check(value(bad) == nil, "refuses \(bad.prefix(20))")
    }
    check(value("formula.a", 0, ["a": "formula.b", "b": "formula.a"]) == nil, "a formula can't use itself")
    // Each doubles the one before.
    var bomb = ["f0": "'xxxxxxxxxx'"]
    for n in 1...60 { bomb["f\(n)"] = "formula.f\(n - 1) + formula.f\(n - 1)" }
    let start = Date()
    check(value("formula.f60", 0, bomb) == nil && Date().timeIntervalSince(start) < 0.5, "formulas can't fill the memory")
}

func testDatabases() {
    let text = """
    filters: file.inFolder("Torts")
    formulas:
      age: 2026 - year
    properties:
      note.court: {displayName: Court}
    mine: kept
    views:
      - type: cards
        name: Cases
        order: [file.name, court, note.court, formula.age]
        sort: [{property: year, direction: DESC}]
        groupBy: {property: note.court, direction: ASC}
        image: note.cover
    """
    guard var base = try? Database(text) else { return check(false, "reads a database") }
    check(base.views[0].layout == .table && base.views[0].columns == ["file.name", "note.court", "formula.age"], "columns, each once: \(base.views[0].columns ?? [])")
    check(base.title("note.court") == "Court" && base.title("file.mtime") == "Modified" && base.title("formula.age") == "age" && base.title("note.a.b") == "a.b", "names")
    let found = DatabaseResult(base, base.views[0], cases)
    check(found.total == 3 && found.groups.map(\.value.text) == ["HL", "PC"] && found.groups[0].rows.map(\.name) == ["Caparo", "Donoghue v Stevenson"] && found.problem == nil, "filtered, sorted and grouped: \(found.groups.map { ($0.value.text, $0.rows.map(\.name)) })")
    base.views[0].sort(by: "note.year")
    check(base.views[0].sorts.isEmpty && base.text.contains("image: note.cover") && base.text.contains("type: cards") && base.text.contains("mine: kept"), "keeps what it does not know: \(base.text)")
    check((try? Database(base.text)) == base, "and reads it back")

    var view = DatabaseView(name: "All")
    let all = Database()
    func names(_ view: DatabaseView) -> [String] { DatabaseResult(all, view, cases).groups.flatMap { $0.rows.map { String($0.name.prefix(3)) } } }
    check(names(view) == ["Cap", "Car", "Don", "Inb", "Wag"] && DatabaseResult(all, view, cases).columns.prefix(4) == ["file.name", "note.court", "note.topics", "note.year"], "every note, with what they have most")
    view.sort(by: "note.year")
    check(names(view) == ["Car", "Don", "Wag", "Cap", "Inb"], "sorted: \(names(view))")
    view.sort(by: "note.year")
    check(names(view) == ["Cap", "Wag", "Don", "Car", "Inb"], "the other way, with those without a value still last")
    view.sort(by: "note.court")
    view.sort(by: "note.year", adding: true)
    view.sort(by: "note.year", adding: true)
    check(view.sorts == [.init(property: "note.court"), .init(property: "note.year", isDown: true)] && names(view) == ["Car", "Cap", "Don", "Wag", "Inb"], "by two: \(names(view))")
    view.group = .init(property: "note.topics", isDown: true)
    let groups = DatabaseResult(all, view, cases).groups
    check(groups.map(\.value.text) == ["neighbour", "duty", "[[Remoteness]]", ""] && groups[1].rows.count == 2 && groups[3].rows.count == 2 && DatabaseResult(all, view, cases).total == 5, "a list is in each of its groups: \(groups.map(\.value.text))")
    (view.group, view.limit) = (nil, 2)
    check(names(view) == ["Car", "Cap"] && DatabaseResult(all, view, cases).total == 5, "only the first")
    view.limit = nil
    view.tests = ([.test("court == \"HL\""), .test("year < 1900")], true)
    check(names(view).count == 3 && view.tests.isAny && view.filters?.needed == [], "any of them")
    view.filters = .none([.test("court == \"HL\"")])
    check(names(view).count == 3, "none of them")
    view.filters = .test("court ==")
    let broken = DatabaseResult(all, view, cases)
    check(broken.total == 5 && broken.problem?.contains("court ==") == true, "a filter it can't read is named: \(broken.problem ?? "")")

    let shown = ["file.name", "note.a", "note.b"]
    view.move("note.b", before: "file.name", in: shown)
    check(view.columns == ["note.b", "file.name", "note.a"], "columns move")
    view.move("note.b", before: nil, in: view.columns!)
    check(view.columns == ["file.name", "note.a", "note.b"], "to the end")
    view.setWidth("note.a", 10)
    check(view.width("note.a") == 48 && view.width("note.b") == nil, "and have widths")
    view.setWidth("note.a", nil)
    view.lines = nil
    check(view.yaml["columnSize"] == nil && view.yaml["lines"] == .text("all") && view.lines == nil, "or not")
    view.lines = 1
    check(view.lines == 1 && view.yaml["lines"] == nil, "lines")
    check(DataRow.values(of: "topics", in: cases).first.map { $0.value == .text("duty") && $0.count == 2 } == true, "the values notes have")
    for bad in ["just text", "- a", "views: [", "a: 1\nviews: 3"] { check(bad.hasPrefix("a:") == ((try? Database(bad)) != nil), "refuses what is not a database: \(bad)") }

    // Speed, with as many notes as anyone is likely to have.
    let many = (0..<20_000).map { n in row("Folder \(n % 40)/Note \(n * 7919 % 20_000).md", ["court": .text(["HCA", "HL", "PC", "CA"][n % 4]), "year": .number(Double(1800 + n % 226)), "due": .text(Day.today().text), "topics": .list([.text("t\(n % 30)"), .text("u\(n % 7)")])]) }
    view = DatabaseView(name: "Many")
    view.filters = .all([.test("note[\"year\"] >= 1850"), .test("!file.inFolder(\"Folder 3\")"), .test("due < today() + \"1d\"")])
    (view.sorts, view.group) = ([.init(property: "note.due"), .init(property: "note.year", isDown: true)], .init(property: "note.topics"))
    let start = Date(), result = DatabaseResult(all, view, many)
    print("database: \(result.total) of 20,000 notes in \(Date().timeIntervalSince(start)) seconds")
}

func testDatabaseTests() {
    let kinds: [String: DatabaseTest.Kind] = ["note.year": .number, "note.due": .date, "note.topics": .list, "note.done": .checkbox]
    func kind(_ id: String) -> DatabaseTest.Kind { DatabaseTest.fileKind(id) ?? kinds[id] ?? .text }
    for all in DatabaseTest.Kind.allCases { for way in DatabaseTest.ways(all) {
        let property = switch all { case .text: "note.a \"$V\" b"; case .number: "note.year"; case .date: "note.due"; case .list: "note.topics"; case .checkbox: "note.done"; case .folder: "file.folder"; case .tag: "file.tags"; case .link: "file.links" }
        let value = switch way.wants { case .text: "it's $R \"so\" \\ && x"; case .number: "-1.5"; case .date: "2026-12-28"; case .days: "7"; case .nothing: "" }
        let test = DatabaseTest(property: property, way: way.id, value: value)
        guard let text = test.expression(all) else { check(false, "\(way.id) makes an expression"); continue }
        check(DatabaseTest(text, kind: kind) == test, "\(all) \(way.id) comes back from \(text): \(DatabaseTest(text, kind: kind))")
        check((try? Expression.read(text)) != nil, "and can be read: \(text)")
    } }
    check(DatabaseTest("court == \"HL\" || x", kind: kind) == DatabaseTest(property: "", way: "", value: "court == \"HL\" || x"), "others stay as they are written")
    check(DatabaseTest("note.year >= 1990", kind: kind) == DatabaseTest(property: "note.year", way: "ge", value: "1990"), "written by hand")
    check(DatabaseTest(property: "note.year", way: "ge", value: "x").expression(.number) == nil && DatabaseTest(property: "note.a", way: "is").expression(.text) == nil, "not finished")
    let start = DatabaseTest.start(["file.inFolder(\"Torts\")", "note.court == \"HCA\"", "note.topics.contains(\"duty\")", "file.hasTag(\"exam\")", "note.done == true", "note.year >= 1990", "note.due < today()"].map { DatabaseTest($0, kind: kind) }, today: Day("2026-12-28")!)
    check(start.folder == "Torts" && start.properties == [Property(name: "court", value: .text("HCA")), Property(name: "topics", value: .list(["duty"])), Property(name: "tags", value: .list(["exam"])),
                                                          Property(name: "done", value: .checkbox(true)), Property(name: "year", value: .number(1990))], "what a new note starts with: \(start)")
}

func testPropertyChanges() throws {
    func change(_ text: String, _ name: String, _ value: Property.Value?) throws -> String {
        let units = Array(text.utf16)
        return try PropertyChange.edit(units, name, to: value).map { String(decoding: TextEdit.apply([$0], to: units), as: UTF16.self) } ?? text
    }
    check(try change("Hello\n", "court", .text("HCA")) == "---\ncourt: HCA\n---\nHello\n", "a note with none")
    check(try change("---\n# mine\ncourt: HL # old\nyear: 1932\n---\nHello\n", "court", .text("HCA")) == "---\n# mine\ncourt: HCA # old\nyear: 1932\n---\nHello\n", "changes only the one")
    check(try change("---\r\na: 1\r\n---\r\nHello\r\n", "a", .number(2)) == "---\r\na: 2\r\n---\r\nHello\r\n", "with its own line breaks")
    check(try change("---\na: 1\n---\nHello\n", "a", nil) == "Hello\n" && change("---\na: 1\n---", "a", nil) == "", "takes out the last")
    check(try change("Hello", "a", nil) == "Hello", "nothing to take out")
    check((try? change("---\na: 1\n? odd\n---\n", "a", .number(2))) == nil, "leaves alone what it can't read")

    // Saving a note must not make it look new.
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("ragstone-made-\(UUID().uuidString).md"), made = Date(timeIntervalSince1970: 1_000_000_000)
    defer { try? FileManager.default.removeItem(at: file) }
    try NoteIO.write(Data("a".utf8), to: file)
    try FileManager.default.setAttributes([.creationDate: made], ofItemAtPath: file.path)
    try NoteIO.write(Data("bc".utf8), to: file)
    check(Fingerprint(file)?.created == made && Fingerprint(file)?.bytes == 2, "a note keeps the date it was made")
}
