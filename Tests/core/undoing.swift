import Foundation

/// Random changes, all taken back and made again.
func testUndoSteps() {
    var text = Array("Start 😀 here".utf16), steps = UndoSteps(), seen = [text], random = SystemRandomNumberGenerator(), now = Date()
    func apply(_ edit: TextEdit) { text = TextEdit.apply([edit], to: text) }
    for n in 0..<400 {
        let start = Int.random(in: 0...text.count, using: &random), length = Int.random(in: 0...min(4, text.count - start), using: &random)
        let new = Array(["", "a", "bc", "\n", "---"][n % 5].utf16)
        let step = UndoSteps.Step(start: start, old: Array(text[start..<(start + length)]), new: new)
        guard step.old != step.new, String(validating: step.old, as: UTF16.self) != nil else { continue }
        apply(step.redoing)
        steps.add(step, isTyping: false)
        seen.append(text)
    }
    let last = text
    for was in seen.dropLast().reversed() { if let edit = steps.undo() { apply(edit) }; check(text == was, "undone") }
    check(steps.undo() == nil, "nothing left")
    for next in seen.dropFirst() { if let edit = steps.redo() { apply(edit) }; check(text == next, "made again") }
    check(text == last && steps.redo() == nil, "all of it")

    // Typing
    steps = UndoSteps()
    func type(_ s: String, at start: Int, after gap: TimeInterval = 0.1) { now += gap; steps.add(.init(start: start, old: [], new: Array(s.utf16)), isTyping: true, now: now) }
    for (n, c) in ["o", "n", "e"].enumerated() { type(c, at: n) }
    check(steps.done == [.init(start: 0, old: [], new: Array("one".utf16))], "a word is one step")
    type("x", at: 3, after: 2)
    check(steps.done.count == 2, "a pause starts another")
    type("y", at: 0)
    check(steps.done.count == 3, "so does another place")
    type("\n", at: 1)
    type("z", at: 2)
    check(steps.done.count == 5 || steps.done.count == 4, "and a new line")
    let count = steps.done.count
    for n in [5, 4, 3] { now += 0.1; steps.add(.init(start: n, old: Array("q".utf16), new: []), isTyping: true, now: now) }
    check(steps.done.count == count + 1 && steps.done.last?.old.count == 3 && steps.done.last?.start == 3, "deleting backwards is one too")
    _ = steps.undo()
    type("k", at: 0)
    check(steps.undone.isEmpty, "typing ends what could be made again")
}
