import Foundation

/// What has been changed in a text, to take it back. Each step holds exactly what was replaced and by what, so that
/// steps made by typing and by anything else can be taken back in turn.
struct UndoSteps {
    struct Step: Equatable {
        /// In UTF-16 units.
        var start: Int
        var old: [UInt16], new: [UInt16]

        var undoing: TextEdit { TextEdit(range: NSRange(location: start, length: new.count), text: String(decoding: old, as: UTF16.self)) }
        var redoing: TextEdit { TextEdit(range: NSRange(location: start, length: old.count), text: String(decoding: new, as: UTF16.self)) }
    }

    private static let most = 1_000
    /// Typing goes on with the last step until there is a pause this long.
    private static let pause: TimeInterval = 1
    private(set) var done: [Step] = [], undone: [Step] = []
    private var last = Date.distantPast, isOpen = false

    /// Notes a change. Letters typed or deleted one after another make one step; `isTyping` is false for anything else.
    mutating func add(_ step: Step, isTyping: Bool, now: Date = Date()) {
        guard step.old != step.new else { return }
        undone = []
        defer { (last, isOpen) = (now, isTyping) }
        if isTyping, isOpen, now.timeIntervalSince(last) < Self.pause, let joined = done.last.flatMap({ Self.join($0, step) }) {
            done[done.count - 1] = joined
        } else {
            done.append(step)
            if done.count > Self.most { done.removeFirst() }
        }
    }

    /// One letter can be two units long.
    private static func join(_ a: Step, _ b: Step) -> Step? {
        if a.old.isEmpty, b.old.isEmpty, b.new.count <= 2, !b.new.contains(U.lf), b.start == a.start + a.new.count { return Step(start: a.start, old: [], new: a.new + b.new) }
        if a.new.isEmpty, b.new.isEmpty, b.old.count <= 2, b.start + b.old.count == a.start { return Step(start: b.start, old: b.old + a.old, new: []) }
        return nil
    }

    /// The change that takes back the last step.
    mutating func undo() -> TextEdit? {
        guard let step = done.popLast() else { return nil }
        undone.append(step)
        isOpen = false
        return step.undoing
    }

    mutating func redo() -> TextEdit? {
        guard let step = undone.popLast() else { return nil }
        done.append(step)
        isOpen = false
        return step.redoing
    }
}
