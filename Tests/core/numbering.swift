import Foundation

/// Numbering, moving, tidying and adding footnotes.
func testFootnoteOrder() {
    func run(_ steps: [[TextEdit]], _ text: String) -> String { steps.reduce(text) { TextEdit.apply($1, to: $0) } }
    func renumbered(_ text: String) -> String? { FootnoteOrder.renumber(text, Footnotes(text)).map { TextEdit.apply($0.edits, to: text) } }
    func tidied(_ text: String, _ renumbers: Bool = true, _ converts: Bool = false) -> String? { FootnoteTidy.tidy(text, .init(renumbers: renumbers, convertsInline: converts)).map { TextEdit.apply($0.edits, to: text) } }
    func same(_ got: String?, _ want: String?, _ what: String, line: Int = #line) { check(got == want, "\(what): \(got?.debugDescription ?? "nil")", line: line) }

    // Numbered again
    same(renumbered("C first.[^3] A.[^1] B.[^2]\n\n[^1]: Alpha.\n[^2]: Beta.\n    More beta.\n[^3]: Gamma.\n"), "C first.[^1] A.[^2] B.[^3]\n\n[^1]: Gamma.\n[^2]: Alpha.\n[^3]: Beta.\n    More beta.\n", "put in order")
    same(renumbered("A.[^1] B.[^2]\n\n[^1]: Alpha.\n[^2]: Beta.\n"), nil, "already in order")
    same(renumbered("A.[^1] B.[^2]\n\n[^1]: Alpha.\n[^2]: Beta.\n[^3]: Gamma.\n"), nil, "cut and not pasted yet")
    same(renumbered("B.[^2]\n\n[^2]: Beta.\n\nA.[^1]\n\n[^1]: Alpha.\n"), "B.[^1]\n\n[^1]: Beta.\n\nA.[^2]\n\n[^2]: Alpha.\n", "written apart")
    same(renumbered("A.[^é😀] B.[^é😀] C.[^1]\n\n[^é😀]: One.\n[^1]: Two."), "A.[^1] B.[^1] C.[^2]\n\n[^1]: One.\n[^2]: Two.", "used twice")

    // "(n 1)" follows its footnote
    let was = "A.[^1] B.[^2]\n\n[^1]: Mabo.\n[^2]: *Mabo* (n 1) 4.\n", moved = "B.[^2] A.[^1] C.[^3]\n\n[^1]: Mabo.\n[^2]: Wik.\n[^3]: *Mabo* (n 1) 4, *Wik* (n 2), (n 9).\n"
    let settled = FootnoteOrder.settle(moved, Footnotes(moved), from: ["label:1", "label:2", "label:3"], renumbers: true, follows: true)
    same(settled.map { run($0.steps, moved) }, "B.[^1] A.[^2] C.[^3]\n\n[^1]: Wik.\n[^2]: Mabo.\n[^3]: *Mabo* (n 2) 4, *Wik* (n 1), (n 9).\n", "both follow")
    check(settled?.keys == ["label:1", "label:2", "label:3"], "\(settled?.keys ?? [])")
    let added = "New.[^new] " + was + "[^new]: Ibid.\n"
    same(TextEdit.apply(FootnoteOrder.follow(Footnotes(added), from: Footnotes(was).keys), to: added), added.replacingOccurrences(of: "(n 1)", with: "(n 2)"), "one added before")
    check(FootnoteOrder.settle(was, Footnotes(was), from: Footnotes(was).keys, renumbers: true, follows: true)?.steps.isEmpty == true, "nothing moved")

    // Tidied
    same(tidied("First.[^b]\n\n[^b]: Second def.\n\nThen.[^a] And.^[Inline one.]\n\n[^a]: First def.\n\nMore text.", true, true), "First.[^1]\n\nThen.[^2] And.[^3]\n\nMore text.\n\n[^1]: Second def.\n[^2]: First def.\n[^3]: Inline one.\n", "to the bottom")
    same(tidied("A.[^1]\n\n[^1]: Line one.\n    Line two.\n\nBody."), "A.[^1]\n\nBody.\n\n[^1]: Line one.\n    Line two.\n", "of two lines")
    same(tidied("A.[^1] B.[^2]\n\n[^1]: One.\n[^2]: Two.\n"), "A.[^1] B.[^2]\n\n[^1]: One.\n[^2]: Two.\n", "tidy already")
    same(tidied("A.[^1]\n\n[^1]: One.\n[^x]: Unused.\n[^1]: Again.\n\n```\na\n\n\n\nb\n```\n"), "A.[^1]\n\n```\na\n\n\n\nb\n```\n\n[^1]: One.\n[^x]: Unused.\n[^1-1]: Again.\n", "all are kept, and code as it was")
    same(tidied("A.[^1]\n\n## Bibliography\n\nBook\n\n[^1]: One.\n"), "A.[^1]\n\n[^1]: One.\n\n## Bibliography\n\nBook\n", "above the bibliography")
    same(tidied("[^1]: One.\r\nA.[^1]\r\n"), "A.[^1]\r\n\r\n[^1]: One.\r\n", "as Windows writes lines")
    check(tidied("A.[^1]\n\n[^1]: One.\n\n```\nnever closed\n") == nil, "left alone where they would end up in code")
    same(Footnotes.removed(from: "one[^1]two ^[in] `[^1]`\n\n[^1]: Note.\n    More.\n").split(whereSeparator: \.isWhitespace).joined(separator: " "), "one two `[^1]`", "counted without")

    // Added
    func add(_ marked: String, _ options: FootnoteTidy.Options = .init()) -> String? {
        let caret = (marked as NSString).range(of: "|").location, text = marked.replacingOccurrences(of: "|", with: "")
        guard let new = FootnoteTidy.add(text, at: caret, options) else { return nil }
        let made = NSMutableString(string: run(new.steps, text))
        made.insert("›", at: new.text)
        made.insert("‹", at: new.reference)
        return made as String
    }
    same(add("Held |. Then.[^1]\n\n[^1]: *Mabo* (n 1).\n"), "Held[^1]‹ . Then.[^2]\n\n[^1]: ›\n[^2]: *Mabo* (n 2).\n", "the space before a stop is left")
    same(add("Held|. Then.[^1]\n\n[^1]: One.\n"), "Held.[^1]‹ Then.[^2]\n\n[^1]: ›\n[^2]: One.\n", "after the stop, and numbered first")
    same(add("He said ‘no|.’ Then."), "He said ‘no.’[^1]‹ Then.\n\n[^1]: ›\n", "after the quotation")
    same(add("|"), "[^1]‹\n\n[^1]: ›\n", "in an empty note")
    same(add("A.[^1]\n\n[^1]: One.\n\n|"), "A.[^1]\n\n[^2]‹\n\n[^1]: One.\n[^2]: ›\n", "below the others")
    same(add("A.|\n\n# References\nBook"), "A.[^1]‹\n\n[^1]: ›\n\n# References\nBook", "above the references")
    same(add("A.[^x] B|.\n\n[^x]: One.\n", .init(renumbers: false)), "A.[^x] B.[^1]‹\n\n[^x]: One.\n[^1]: ›\n", "without numbering the rest")
    check(add("A.[^1]\n\n[^1]: One| two.\n") == nil && add("```\nco|de\n```\n") == nil && add("A ^[in|line] b") == nil, "not in a footnote or code")

    // Going between them
    let text = "First claim.[^1] Second claim.[^2]\n\n[^1]: *Mabo* (1992) 175 CLR 1.\n[^2]: Ibid 4", found = Footnotes(text), ns = text as NSString
    let end = ns.range(of: "CLR 1.").upperBound, one = ns.range(of: "[^1]").upperBound, two = ns.range(of: "[^2]").upperBound
    check(found.place(at: ns.range(of: "Mabo").location)?.reference == one && found.place(at: ns.length)?.reference == two && found.place(at: 3) == nil, "back to the number")
    check(found.isFinished(at: end, in: text) && !found.isFinished(at: end - 1, in: text) && !found.isFinished(at: ns.length, in: text) && !found.isFinished(at: 12, in: text), "when one is finished")
    check(Footnotes(text + ".").isFinished(at: ns.length + 1, in: text + "."), "with its stop")
    check(found.footnote(near: one - 2)?.number == 1 && found.footnote(near: one + 5)?.number == 1 && found.footnote(near: 2) == nil, "the one before the caret")
}

/// Random notes: nothing written is ever lost, and tidying twice is the same as once.
func testFootnoteChaos() {
    var random = SystemRandomNumberGenerator()
    let parts = ["Text.", " ", "\n", "\n\n", "[^1]", "[^2]", "[^a]", "\n[^1]: One.", "\n[^2]: Two (n 1).\n    more", "\n[^a]: A (n 2).\n", "^[in *one*]", "`c [^1]`", "\n```\n", "%%", "\n# Bibliography\n", "😀", "\r\n", "    in", "\n\n\n", "- item", "| a |"]
    var changed = 0
    for _ in 0..<4_000 {
        let text = (0..<Int.random(in: 1...16, using: &random)).map { _ in parts.randomElement(using: &random)! }.joined()
        for options in [FootnoteTidy.Options(), .init(renumbers: false, convertsInline: true)] {
            guard let (edits, _) = FootnoteTidy.tidy(text, options) else { continue }
            let once = TextEdit.apply(edits, to: text)
            check(zip(edits, edits.dropFirst()).allSatisfy { NSMaxRange($0.range) <= $1.range.location }, "in order, apart: \(text.debugDescription)")
            if once != text { changed += 1 }
            let twice = FootnoteTidy.tidy(once, options).map { TextEdit.apply($0.edits, to: once) }
            check(twice == once, "once is enough: \(text.debugDescription) \(once.debugDescription) \(twice?.debugDescription ?? "nil")")
        }
        let caret = Int.random(in: 0...text.utf16.count, using: &random)
        guard String(validating: Array(text.utf16.prefix(caret)), as: UTF16.self) != nil, let new = FootnoteTidy.add(text, at: caret) else { continue }
        let made = new.steps.reduce(text) { TextEdit.apply($1, to: $0) }
        check(Footnotes(made).definitions.count == Footnotes(text).definitions.count + 1, "one more: \(text.debugDescription) at \(caret) \(made.debugDescription)")
    }
    check(changed > 500, "\(changed) changed")
    let long = (1...1_000).reversed().map { "Claim \($0).[^\($0)]\n\n" }.joined() + (1...1_000).map { "[^\($0)]: *Case* (n \($0)) 5.\n" }.joined()
    let start = ContinuousClock.now
    _ = FootnoteOrder.settle(long, Footnotes(long), from: (1...1_000).map { "label:\($0)" }, renumbers: true, follows: true)
    let settle = ContinuousClock.now - start
    _ = FootnoteTidy.add(long, at: 5)
    print("footnotes: 1000 put in order in \(settle), one added in \(ContinuousClock.now - start - settle)")
    check(settle < .seconds(3), "speed")
}
