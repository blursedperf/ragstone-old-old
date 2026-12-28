import AppKit

/// Making, renaming, moving and removing files and folders.
extension MainWindowController {
    /// Beside the open file, or at the top of the folder.
    @objc func newNote(_ sender: Any?) { newNote(in: currentFolder) }
    @objc func newFolder(_ sender: Any?) { newFolder(in: currentFolder) }
    @objc func renameFile(_ sender: Any?) { if let file = content.file { askName(for: file) } }

    private var currentFolder: URL? { content.file?.deletingLastPathComponent() ?? tabs.finder?.root }

    /// Finds a file or folder again by its path, refusing one that leads outside.
    private func url(_ path: String) -> URL? {
        guard let finder = tabs.finder else { return nil }
        return path.isEmpty ? finder.root : finder.file(at: path) ?? finder.folder(at: path)
    }

    func perform(_ action: FileAction, _ path: String) {
        guard let url = url(path) else { return NSSound.beep() }
        let folder = tabs.finder?.file(at: path) == nil ? url : url.deletingLastPathComponent()
        switch action {
        case .newNote: newNote(in: folder)
        case .newFolder: newFolder(in: folder)
        case .rename: askName(for: url)
        case .pin: pins.toggle(path)
        case .showInFinder: NSWorkspace.shared.activateFileViewerSelecting([url])
        case .trash: trash(url)
        }
        filesChanged()
    }

    private func newNote(in folder: URL?) {
        guard let folder else { return }
        attempt {
            let file = NoteIO.freeURL(in: folder, base: "Untitled", ext: "md")
            try Data().write(to: file, options: .withoutOverwriting)
            show(file)
        }
    }

    private func newFolder(in parent: URL?) {
        guard let parent else { return }
        ask("New folder in “\(parent.lastPathComponent)”", "Make", NoteIO.freeURL(in: parent, base: "New Folder", ext: nil).lastPathComponent) { [weak self] name in
            self?.attempt {
                try FileManager.default.createDirectory(at: parent.appendingPathComponent(NoteIO.validName(name), isDirectory: true), withIntermediateDirectories: false)
            }
            self?.filesChanged()
        }
    }

    private func askName(for url: URL) {
        let isNote = FileKind(url) == .note
        ask("Rename “\(url.lastPathComponent)”", "Rename", isNote ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent) { [weak self] in
            self?.rename(url, to: $0)
        }
    }

    func rename(_ url: URL, to raw: String) {
        attempt {
            var name = try NoteIO.validName(raw)
            let isFolder = url.hasDirectoryPath
            if !isFolder, FileKind(ext: (name as NSString).pathExtension) != FileKind(url) { name += "." + url.pathExtension }
            if name != url.lastPathComponent { try move(url, to: url.deletingLastPathComponent().appendingPathComponent(name, isDirectory: isFolder)) }
        }
    }

    func move(_ path: String, into folder: String) {
        guard let url = url(path), let target = self.url(folder), target.hasDirectoryPath else { return NSSound.beep() }
        attempt { try move(url, to: target.appendingPathComponent(url.lastPathComponent, isDirectory: url.hasDirectoryPath)) }
    }

    private func move(_ old: URL, to new: URL) throws {
        guard readyToChangeFiles() else { return }
        // RENAME_EXCL refuses to replace an existing item, with no gap between check and move.
        // A change of letter case alone finds itself on a case-insensitive disk, so allow that.
        let sameItem = new.path.lowercased() == old.path.lowercased()
        guard renamex_np(old.path, new.path, sameItem ? 0 : UInt32(RENAME_EXCL)) == 0 else { throw errno == EEXIST ? NoteError.exists : NoteError.system(errno) }
        moved(old, to: new)
        filesChanged()
    }

    private func trash(_ url: URL) {
        guard readyToChangeFiles() else { return }
        attempt {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            panes.trashed(url)
        }
    }

    /// Everything is saved first, so that nothing is written to a file's old place.
    private func readyToChangeFiles() -> Bool {
        linkUpdater.wait()
        return panes.saveAll()
    }

    /// Looks at the folder again now, without waiting to be told.
    func filesChanged() {
        indexer?.refresh()
        drawbridge.refresh()
    }

    // MARK: Asking

    private func ask(_ title: String, _ button: String, _ name: String, _ done: @escaping (String) -> Void) {
        guard let window else { return }
        let alert = NSAlert(), field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        alert.messageText = title
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancel")
        field.stringValue = name
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { if $0 == .alertFirstButtonReturn { done(field.stringValue) } }
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch {
            if let window { NSAlert(error: error).beginSheetModal(for: window) }
        }
    }
}
