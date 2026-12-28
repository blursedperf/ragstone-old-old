import AppKit

/// Following [[links]].
extension MainWindowController {
    func follow(_ text: String) {
        guard let note = editor.note, let finder = tabs.finder else { return }
        let link = NoteLink(text)
        if link.name.isEmpty {
            if let heading = link.heading { editor.show(heading: heading) }
            return
        }
        do {
            guard let file = try finder.resolveLink(link.name, from: note) ?? make(link.name, from: note, finder),
                  sidebar(open: file) else { return }
            sidebar.setOpenNote(file, reveal: true)
            content.focus()
            if let heading = link.heading { editor.show(heading: heading) }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "“\(link.name)” could not be made"
            if let window { alert.beginSheetModal(for: window) }
        }
    }

    /// Offers to make the note a link names: beside this one, or by its path from the top folder.
    private func make(_ name: String, from note: URL, _ finder: FileFinder) throws -> URL? {
        let isFile = FileKind(ext: (name as NSString).pathExtension)
        guard isFile == nil || isFile == .note else {
            throw NoteError.missing
        }
        guard confirmNewNote(name) else { return nil }
        let url = try Self.makeNote(name, from: note, finder)
        sidebar.refresh()
        return url
    }

    static func makeNote(_ name: String, from note: URL, _ finder: FileFinder) throws -> URL {
        var parts = name.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        var file = try NoteIO.validName(parts.removeLast())
        if FileKind(ext: (file as NSString).pathExtension) != .note { file += ".md" }
        let folder = parts.isEmpty ? note.deletingLastPathComponent() : try finder.makeFolder(parts)
        let url = folder.appendingPathComponent(file)
        try Data().write(to: url, options: .withoutOverwriting)
        return url
    }

    private func confirmNewNote(_ name: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Make a note called “\(name)”?"
        alert.informativeText = "This link does not lead to a note yet."
        alert.addButton(withTitle: "Make Note")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }
}
