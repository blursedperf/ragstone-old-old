import Foundation

func testNoteDatabases() {
    func all(_ text: String) -> [NoteDatabase] { let units = Array(text.utf16); return NoteDatabase.all(in: BlockParser.parse(units), units) }
    let text = "Text\n![[Cases.base]]\n\n```base\nviews: []\n```\n```swift\n![[No.base]]\n```\n![[Law/Cases.base#To review]]\n> ![[Quoted.base]]\n![[Plan.pdf]]\n~~~ Base\n~~~"
    let found = all(text), ns = text as NSString
    check(found.map(\.source) == [.file("Cases.base", view: nil), .block("views: []\n", NSRange(location: 8, length: 10)), .file("Law/Cases.base", view: "To review"), .block("", NSRange(location: 9, length: 0))], "found: \(found.map(\.source))")
    check(found.map { [$0.first, $0.count] } == [[1, 1], [3, 3], [9, 1], [12, 2]] && ns.substring(with: found[1].range) == "```base\nviews: []\n```", "where they are: \(found)")
    check(all("```base\nviews: []\n").isEmpty && all("Some ![[Cases.base]] text").isEmpty && all("```\n```base\nx\n```").isEmpty, "not closed, not alone, and in code")
    check(Embed.parse(ArraySlice("![](Law%20notes/Cases.base)".utf16))?.target == "Law notes/Cases.base", "the other way to embed")

    let line = NSRange(location: 10, length: 5), body = "123456789\nabcde\n123" as NSString
    func snap(_ lo: Int, _ hi: Int, from: Int) -> [Int] { let r = DrawnLines.snapped(NSRange(location: lo, length: hi - lo), from: NSRange(location: from, length: 0), round: [line], byMouse: false); return [r.location, NSMaxRange(r)] }
    check(snap(5, 12, from: 5) == [5, 15] && snap(12, 18, from: 18) == [10, 18] && snap(11, 13, from: 5) == [11, 13] && snap(1, 4, from: 1) == [1, 4], "selections take all of it")
    func joined(_ at: Int, _ length: Int, _ new: String) -> DrawnLines.Side? { DrawnLines.joined(line, by: NSRange(location: at, length: length), new, in: body) }
    check(joined(15, 1, "") == .below && joined(9, 1, "") == .above && joined(15, 0, "x") == .below && joined(15, 0, "\n") == nil && joined(2, 1, "") == nil, "changes that would join a line to it")
    check(SlashMenu.matches("data", in: SlashMenu.items() + SlashMenu.databases(["Law/Cases.base"])).prefix(3).map(\.name) == ["Database", "Database written in this note", "Cases"], "in the / menu")
}
