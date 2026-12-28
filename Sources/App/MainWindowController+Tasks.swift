import AppKit

/// Changing tasks from the Drawbridge.
extension MainWindowController {
    @objc func showTasks(_ sender: Any?) {
        guard let window, tabs.finder != nil else { return }
        drawbridge.open(over: window)
        drawbridge.show(.tasks)
    }

    @objc func addTask(_ sender: Any?) {
        guard let window, tabs.finder != nil else { return }
        drawbridge.open(over: window, typing: DrawbridgeMode.newTask.rawValue)
    }

    func change(_ item: TaskItem, _ change: TaskChange) {
        do {
            // The list may be a moment behind the note.
            if try !edit(item.note, { TaskEditor.edit($0, item.task, change) }) { NSSound.beep() }
        } catch { report(error, item.note) }
        indexer?.refresh()
    }

    func addTask(_ text: String, due: Day?) {
        guard let finder = tabs.finder else { return }
        do {
            if finder.file(at: DrawbridgeSearch.inbox) == nil {
                try Data().write(to: finder.root.appendingPathComponent(DrawbridgeSearch.inbox), options: .withoutOverwriting)
                sidebar.refresh()
            }
            _ = try edit(DrawbridgeSearch.inbox) { TaskEditor.add(text, due: due, to: $0) }
        } catch { report(error, DrawbridgeSearch.inbox) }
        indexer?.refresh()
    }

    /// Changes a note in its tab, where it can be undone, or on disk if it is not open.
    /// Returns false if there was nothing to change.
    private func edit(_ path: String, _ make: ([UInt16]) -> TextEdit?) throws -> Bool {
        guard let file = tabs.finder?.file(at: path) else { throw NoteError.missing }
        if let editor = tabs.tabs.first(where: { $0.editor.note == file })?.editor {
            guard let change = make(Array(editor.textView.string.utf16)) else { return false }
            editor.apply([change])
            editor.save()
            return true
        }
        linkUpdater.wait()
        let (text, data) = try NoteIO.read(file)
        let units = Array(text.utf16)
        guard let change = make(units) else { return false }
        // Leave the note alone if something else changed it just now.
        guard try NoteIO.readData(file) == data else { return false }
        try NoteIO.write(Data(String(decoding: TextEdit.apply([change], to: units), as: UTF16.self).utf8), to: file)
        return true
    }

    private func report(_ error: Error, _ path: String) {
        let alert = NSAlert(error: error)
        alert.messageText = "“\(FolderMap.name(path))” could not be changed"
        alert.informativeText = error.localizedDescription
        if let window { alert.beginSheetModal(for: window) }
    }
}
