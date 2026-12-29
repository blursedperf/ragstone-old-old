import AppKit

/// Numbers a note's footnotes again a moment after one was moved, added or taken out, and keeps each "(n 3)" on the
/// footnote it was written about. Only in notes that are checked, and only in the editor that was typed in.
final class FootnoteKeeper {
    private unowned let editor: EditorController
    /// What the footnotes were known by when all was last in order.
    private var keys: [String]?
    private var wasTyped = false, wait: Timer?

    init(_ editor: EditorController) {
        self.editor = editor
        NotificationCenter.default.addObserver(self, selector: #selector(looked), name: CiteCoordinator.changed, object: editor.textView)
    }

    func reset() {
        wait?.invalidate()
        (keys, wasTyped) = (nil, false)
    }

    /// The citations were looked through, perhaps for the first time.
    @objc private func looked() {
        guard keys == nil, let found = editor.cites.latest?.footnotes, found.isSettled else { return }
        keys = found.keys
    }

    /// What is undone is not done over again.
    func changed(byTyping isTyped: Bool, isUndo: Bool) {
        wasTyped = !isUndo && (wasTyped || isTyped)
        wait?.invalidate()
        guard editor.cites.isOn else { return keys = nil }
        wait = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { [weak self] _ in self?.look() }
    }

    private func look() {
        // Not while a cell or a value is being typed in, which is not in the text yet.
        let holder = editor.textView.window?.firstResponder as? NSView, isBusy = holder.map { $0 !== editor.textView && $0.isDescendant(of: editor.textView) } ?? false
        guard let found = editor.cites.latest?.footnotes, !isBusy, !editor.textView.hasMarkedText() else {
            if editor.cites.isOn { wait = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in self?.look() } }
            return
        }
        settle(found)
    }

    /// Does now what is waiting to be done.
    func finish() {
        guard wait?.isValid == true, editor.cites.isOn else { return }
        wait?.invalidate()
        settle(Footnotes(editor.textView.string))
    }

    private func settle(_ found: Footnotes) {
        guard found.isSettled else { return }
        let settings = FootnoteSettings.current, before = keys, isTyped = wasTyped
        (keys, wasTyped) = (found.keys, false)
        guard isTyped, let before, let (steps, new) = FootnoteOrder.settle(editor.textView.string, found, from: before, renumbers: settings.renumbers, follows: settings.follows) else { return }
        keys = new
        editor.change(steps)
    }
}
