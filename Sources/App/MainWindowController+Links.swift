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

    // MARK: Renaming

    /// Notes in tabs are changed there, where it can be undone. The rest are changed on disk.
    func updateLinks(from old: URL, to new: URL) {
        guard let finder = tabs.finder else { return }
        let root = finder.root
        let open = Set(tabs.tabs.compactMap(\.editor.note))
        linkUpdater.update(root: root, from: old, to: new, open: open) { [weak self] rewriter, result in
            guard let self, self.tabs.finder === finder else { return }
            var failed = result.failed
            for note in open {
                let path = String(note.path.dropFirst(root.path.count + 1))
                if let editor = self.tabs.tabs.first(where: { $0.editor.note == note })?.editor {
                    if editor.updateLinks(rewriter, path: path) > 0 { failed.append(path) }
                } else {
                    // Its tab was closed in the meantime.
                    self.linkUpdater.update(root: root, from: old, to: new, open: open.subtracting([note])) { _, _ in }
                }
            }
            finder.refresh { [weak self] in self?.tabs.diskChanged() }
            if !failed.isEmpty { self.reportLinks(failed.sorted(), new) }
        }
    }

    private func reportLinks(_ notes: [String], _ file: URL) {
        let alert = NSAlert()
        alert.messageText = "Some links to “\(file.lastPathComponent)” could not be updated"
        let shown = notes.prefix(8).joined(separator: "\n") + (notes.count > 8 ? "\nand \(notes.count - 8) more" : "")
        alert.informativeText = "Links can’t hold the characters [ ] | # or ^, and a note that was being changed is left alone. Check these notes:\n\n" + shown
        if let window { alert.beginSheetModal(for: window) }
    }
}
