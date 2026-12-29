import Foundation

private func rules(_ text: String) -> [CiteIssue] { CiteFootnote(text).issues + CiteStyle.check(text) }

func testCitations() {
    for text in rightFootnotes { check(rules(text).isEmpty, "right: \(text) \(rules(text).map(\.rule))") }
    for (text, rule) in wrongFootnotes {
        let before = rules(text), own = before.filter { $0.rule == rule }
        check(!own.isEmpty, "\(rule): \(text)")
        guard own.contains(where: { $0.fix != nil }) else { continue }
        // Putting it right settles it, and makes no new mistake.
        let fixed = CiteIssue.fixing(text, own).text, after = rules(fixed), known = Set(before.map(\.rule))
        check(!after.contains { $0.rule == rule || ($0.severity == .error && !known.contains($0.rule)) }, "\(rule) put right: \(fixed) \(after.map(\.rule))")
    }
    check(CiteIssue.fixing("Jane Smith et al., ‘T’ (2004) 1(1) *A Review* 1.", rules("Jane Smith et al., ‘T’ (2004) 1(1) *A Review* 1.").filter { $0.rule == "et-al" }).text.hasPrefix("Jane Smith et al, ‘T’"), "only the full stop goes")
    check(CiteIssue.fixing("He said word…and.", CiteStyle.check("He said word…and.")).text == "He said word … and.", "no letter goes")
}

func testNoteCitations() {
    let mabo = "*Mabo v Queensland [No 2]* (1992) 175 CLR 1"
    func expect(_ notes: [String], _ wanted: String..., line: Int = #line) {
        let text = "Text" + notes.indices.map { "[^\($0 + 1)] and" }.joined() + ".\n\n" + notes.enumerated().map { "[^\($0 + 1)]: \($1)" }.joined(separator: "\n")
        let found = CiteNote(text).issues.map(\.rule)
        check(found == wanted, "\(notes): \(found)", line: line)
    }
    expect([mabo + ".", "Ibid 30."])
    expect(["Ibid."], "ibid-first")
    expect([mabo + ".", mabo + ", 30."], "use-ibid")
    expect([mabo + ".", "Jane Smith, *Principles* (Federation Press, 2018).", mabo + "."], "repeat-citation")
    expect([mabo + ".", "*Mabo* (n 1) 30."], "use-ibid")
    expect([mabo + ".", "*Wik* (n 5) 30."], "n-missing")
    expect([mabo + "; *R v Gomez* [1993] AC 442.", "Ibid."], "ibid-multiple")
    expect([mabo + ", 30.", "Ibid 30."], "ibid-same-pinpoint")

    let text = "One[^b], two [^a].\n\n```\n[^c]\n```\n\n[^a]: First.\n\n    More.\n[^b]: Second.\n[^d]: Never.\n"
    let notes = Footnotes(text)
    check(notes.all.map(\.label) == ["b", "a"] && notes.all.map(\.text) == ["Second.", "First.\n\n    More."] && notes.definitions.count == 3, "in the order they are read")
    let note = CiteNote(text)
    check(note.issues.map(\.rule).sorted() == ["def-unused", "ref-after-punct", "ref-after-punct", "ref-space"], "\(note.issues.map(\.rule))")
    let typed = "A.[^1]\n\n[^1]: \(mabo)"
    check(CiteNote(typed).issues.map(\.rule) == ["closing-stop"] && CiteNote(typed, .init(caret: typed.utf16.count)).issues.isEmpty, "not while it is typed")
    check(CiteNote(typed, .init(off: ["closing-stop"])).issues.isEmpty, "a rule can be off")

    // Nothing can hold it up
    let start = Date()
    for hostile in [String(repeating: "(", count: 50_000), String(repeating: "A v ", count: 12_000), String(repeating: "*a", count: 25_000), String(repeating: "[1]–", count: 12_000), String(repeating: "Aa Bb, ", count: 7_000), String(repeating: "s 1(a)", count: 990), String(repeating: "Aa of ", count: 990) + "1", String(repeating: "`a", count: 25_000), String(repeating: "^[", count: 25_000)] {
        let one = Date()
        _ = CiteNote("x[^1]\n\n[^1]: " + hostile)
        check(Date().timeIntervalSince(one) < 2, "\(hostile.prefix(8)) took \(Date().timeIntervalSince(one))")
    }
    let essay = (1...300).map { "Words here.[^\($0)] " }.joined() + "\n\n" + (1...300).map { "[^\($0)]: \(rightFootnotes[$0 % rightFootnotes.count])\n" }.joined()
    let read = Date()
    _ = CiteNote(essay)
    print("citations: 300 footnotes in \(Date().timeIntervalSince(read)) seconds, hostile ones in \(read.timeIntervalSince(start))")
}
