import AppKit

/// Following links to notes.
extension MainWindowController {
    func follow(_ link: NoteLink) {
        guard let note = editor.note, let finder = tabs.finder else { return }
        if link.name.isEmpty {
            if let heading = link.heading { editor.show(heading: heading) }
            return
        }
        do {
            guard let file = try finder.resolveLink(link.name, from: note) ?? make(link.name, from: note, finder),
                  open(file) else { return }
            content.focus()
            if let heading = link.heading { editor.show(heading: heading) }
        } catch {
            Dialog.tell("“\(link.name)” could not be made", error.localizedDescription, over: window)
        }
    }

    /// Offers to make the note a link names: beside this one, or by its path from the top folder.
    private func make(_ name: String, from note: URL, _ finder: FileFinder) throws -> URL? {
        let isFile = FileKind(ext: (name as NSString).pathExtension)
        guard isFile == nil || isFile == .note else {
            throw NoteError.missing
        }
        guard confirmNewNote(name) else { return nil }
        return try Self.makeNote(name, from: note, finder)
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
        Dialog("Make a note called “\(name)”?", "This link does not lead to a note yet.", buttons: [("Make Note", .prominent), ("Cancel", .plain)]).run() == 0
    }

    // MARK: Renaming

    /// Notes in tabs are changed there, where it can be undone. The rest are changed on disk.
    func updateLinks(from old: URL, to new: URL) {
        guard let finder = tabs.finder else { return }
        let root = finder.root
        let open = Set(panes.allTabs.compactMap(\.editor.note))
        linkUpdater.update(root: root, from: old, to: new, open: open) { [weak self] rewriter, result in
            guard let self, self.tabs.finder === finder else { return }
            var failed = result.failed
            for note in open {
                let path = String(note.path.dropFirst(root.path.count + 1))
                if let editor = self.panes.allTabs.first(where: { $0.editor.note == note })?.editor {
                    if editor.updateLinks(rewriter, path: path) > 0 { failed.append(path) }
                } else {
                    // Its tab was closed in the meantime.
                    self.linkUpdater.update(root: root, from: old, to: new, open: open.subtracting([note])) { _, _ in }
                }
            }
            finder.refresh { [weak self] in self?.panes.diskChanged() }
            if !failed.isEmpty { self.reportLinks(failed.sorted(), new) }
        }
    }

    private func reportLinks(_ notes: [String], _ file: URL) {
        let shown = notes.prefix(8).joined(separator: "\n") + (notes.count > 8 ? "\nand \(notes.count - 8) more" : "")
        Dialog.tell("Some links to “\(file.lastPathComponent)” could not be updated", "Links can’t hold the characters [ ] | # or ^, and a note that was being changed is left alone. Check these notes:\n\n" + shown, over: window)
    }
}
