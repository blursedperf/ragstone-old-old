import AppKit

/// An open note: what is saved, what is not, and its undo history. When a note shows in more than one
/// pane they share this, so there is one text and one save, however many places it is typed in.
final class NoteDocument {
    private(set) var url: URL
    let undo = UndoManager()
    private(set) var isDirty = false
    /// Many changes are being made as one, and only the last of them counts.
    var isChanging = false
    private var savedData: Data
    /// Set when a save fails or is put off, so that autosave does not keep asking.
    private var autosavePaused = false
    private var autosave: Timer?
    private let holders = NSHashTable<EditorController>.weakObjects()
    /// Editors that undo would act in, because changes were made there.
    private let changedIn = NSHashTable<EditorController>.weakObjects()

    init(_ url: URL, _ data: Data) { (self.url, savedData) = (url, data) }

    var editors: [EditorController] { holders.allObjects }
    /// The same in every editor.
    var text: String { editors.first?.textView.string ?? "" }

    func wasChanged(in editor: EditorController) -> Bool { changedIn.contains(editor) }
    func add(_ editor: EditorController) { holders.add(editor) }

    func remove(_ editor: EditorController) {
        holders.remove(editor)
        // Undo works through the text view that was typed in, which is about to hold something else.
        if changedIn.contains(editor) || editors.isEmpty { undo.removeAllActions() }
        changedIn.remove(editor)
        if editors.isEmpty { autosave?.invalidate() }
    }

    func moved(to url: URL) { self.url = url }

    // MARK: Changes

    /// Text was put in `editor`, or taken out, so do the same in the others.
    func edited(in editor: EditorController, _ range: NSRange, changeInLength delta: Int) {
        guard holders.count > 1 else { return }
        let new = (editor.textView.string as NSString).substring(with: range), old = NSRange(location: range.location, length: range.length - delta)
        for other in editors where other !== editor { other.mirror(old, new, isUndo: undo.isUndoing || undo.isRedoing) }
    }

    func changed(in editor: EditorController) {
        changedIn.add(editor)
        isDirty = true
        autosave?.invalidate()
        guard !autosavePaused else { return }
        autosave = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: false) { [weak self] _ in self?.save() }
    }

    // MARK: Saving

    /// Returns false if the text is still unsaved.
    @discardableResult
    func save() -> Bool {
        autosave?.invalidate()
        guard isDirty else { return true }
        let data = Data(text.utf8)
        do {
            let onDisk: Data?
            do { onDisk = try NoteIO.readData(url) } catch NoteError.missing { onDisk = nil }
            if onDisk != savedData, onDisk != data {
                switch SaveAlerts.conflict(url, missing: onDisk == nil) {
                case .keepMine: break
                case .useDisk:
                    if onDisk == nil { closeAll() } else { try reload() }
                    return true
                case .later:
                    autosavePaused = true
                    return false
                }
            }
            try NoteIO.write(data, to: url)
            savedData = data
            isDirty = false
            autosavePaused = false
            return true
        } catch {
            autosavePaused = true
            SaveAlerts.failed(url, error)
            return false
        }
    }

    /// Called when something in the folder changed. Unsaved text is never touched here.
    func diskChanged() {
        guard !isDirty else { return }
        do {
            if try NoteIO.readData(url, limit: NoteIO.maxBytes) != savedData { try reload() }
        } catch {
            closeAll()
        }
    }

    private func reload() throws {
        let (text, data) = try NoteIO.read(url)
        autosave?.invalidate()
        undo.removeAllActions()
        savedData = data
        isDirty = false
        autosavePaused = false
        for editor in editors { editor.reload(text) }
    }

    private func closeAll() {
        isDirty = false
        for editor in editors { editor.close(hasFolder: true) }
    }
}
