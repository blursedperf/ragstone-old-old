import Foundation

/// Undo for a note. The text view would keep its own, but loses count when anything but typing changes the text. So it
/// is kept from recording, and the shake, the gestures and the buttons that undo all come here.
final class NoteUndo: UndoManager {
    private var steps = UndoSteps()
    private var isWorking = false
    /// Set while something other than typing changes the text.
    var isMade = false
    var onApply: (TextEdit) -> Void = { _ in }

    override init() {
        super.init()
        disableUndoRegistration()
    }

    override var canUndo: Bool { !steps.done.isEmpty }
    override var canRedo: Bool { !steps.undone.isEmpty }
    override var isUndoing: Bool { isWorking }
    override func removeAllActions() { steps = UndoSteps() }
    override func undo() { steps.undo().map(apply) }
    override func redo() { steps.redo().map(apply) }

    func add(_ step: UndoSteps.Step) { if !isWorking { steps.add(step, isTyping: !isMade) } }

    private func apply(_ edit: TextEdit) {
        isWorking = true
        onApply(edit)
        isWorking = false
    }
}
