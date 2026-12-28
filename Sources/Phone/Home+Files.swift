import UIKit

/// Making, renaming, moving and deleting files and folders.
extension Home {
    func perform(_ action: FileAction, _ path: String) {
        guard let url = url(path), let finder else { return tell("“\(FolderMap.name(path))” is no longer there") }
        let folder = finder.file(at: path) == nil ? url : url.deletingLastPathComponent()
        switch action {
        case .newNote: newNote(in: folder)
        case .newFolder:
            ask("New folder in “\(folder.lastPathComponent)”", "Make", "") { [weak self] name in
                self?.attempt { try FileManager.default.createDirectory(at: folder.appendingPathComponent(NoteIO.validName(name), isDirectory: true), withIntermediateDirectories: false) }
                self?.indexer?.refresh()
            }
        case .rename:
            let isTitled = FileKind(url)?.isTitled == true
            ask("Rename “\(url.lastPathComponent)”", "Rename", isTitled ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent) { [weak self] name in
                self?.attempt { self?.move(url, to: try FileFinder.renamed(url, to: name)) }
            }
        case .pin: pins.toggle(path)
        case .trash:
            confirm("Delete “\(url.lastPathComponent)”?", "It goes to Recently Deleted in the Files app if its folder has one, and otherwise to a hidden folder called .trash beside your notes.", "Delete", isDestructive: true) { [weak self] in self?.trash(url) }
        case .showInFinder: break
        }
    }

    func newNote(in folder: URL? = nil) {
        guard let place = folder ?? shown?.deletingLastPathComponent() ?? finder?.root else { return }
        ask("New note in “\(place.lastPathComponent)”", "Make", "") { [weak self] name in
            guard let self, let path = self.path(place) else { return }
            self.attempt { self.perform(.create((path.isEmpty ? "" : path + "/") + (try NoteIO.validName(name)))) }
        }
    }

    func move(_ path: String, into folder: String) {
        guard let old = url(path), let target = url(folder), target.hasDirectoryPath else { return }
        move(old, to: target.appendingPathComponent(old.lastPathComponent, isDirectory: old.hasDirectoryPath))
    }

    /// Everything is saved first, and the move waits its turn, so that nothing is written to the old place.
    private func move(_ old: URL, to new: URL) {
        guard new != old, let finder, let from = path(old), let to = path(new) else { return }
        let move = Move(old: from, new: to), after = { (url: URL) in self.path(url).map { finder.root.appendingPathComponent(move.after($0), isDirectory: false) } ?? url }
        let notes = pages.compactMap { url, page in (page as? NotePage).map { ($0, after(url)) } }
        view.endEditing(true)
        pages.values.forEach { $0.save() }
        NoteFile.queue.async {
            let result = Result { try FileFinder.move(old, to: new) }
            if case .success = result { for (note, url) in notes { note.fileMoved(to: url) } }
            DispatchQueue.main.async {
                if case .failure(let error) = result { return self.tell(error.localizedDescription) }
                self.moved(move, after)
                self.updateLinks(from: old, to: new)
            }
        }
    }

    private func moved(_ move: Move, _ after: (URL) -> URL) {
        tabs = tabs.map(after)
        shown = shown.map(after)
        history.update(after)
        pages = Dictionary(uniqueKeysWithValues: pages.map { url, page in page.moved(to: after(url)); return (after(url), page) })
        pins.apply(move)
        usage.apply(move)
        FolderSettings.apply(move)
        update()
        saveTabs()
        indexer?.refresh()
    }

    /// Open notes are changed on their pages, where it can be undone. The rest are changed on disk.
    private func updateLinks(from old: URL, to new: URL) {
        guard let finder else { return }
        let open = Set(pages.filter { $0.value is NotePage }.keys)
        linkUpdater.update(root: finder.root, from: old, to: new, open: open) { [weak self] rewriter, result in
            guard let self, self.finder === finder else { return }
            var failed = result.failed
            for url in open {
                guard let note = self.pages[url] as? NotePage, let path = self.path(url) else { continue }
                note.whenLoaded {
                    let (edits, missed) = rewriter.edits(for: Array(note.text.text.utf16), note: path)
                    if missed > 0 { failed.append(path) }
                    for edit in edits.reversed() { note.text.replace(edit.range, with: edit.text) }
                    note.save()
                }
            }
            self.indexer?.refresh()
            if !failed.isEmpty { self.tell("Some links could not be updated", "Check these notes:\n" + failed.sorted().prefix(8).joined(separator: "\n")) }
        }
    }

    private func trash(_ url: URL) {
        guard let finder else { return }
        let inside = url.path + "/"
        settle { [weak self] in
            guard let self else { return }
            self.attempt {
                do { try FileManager.default.trashItem(at: url, resultingItemURL: nil) } catch {
                    let bin = finder.root.appendingPathComponent(".trash", isDirectory: true)
                    try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
                    let isFolder = url.hasDirectoryPath, name = isFolder ? url.lastPathComponent : url.deletingPathExtension().lastPathComponent
                    try FileFinder.move(url, to: NoteIO.freeURL(in: bin, base: name, ext: isFolder ? nil : url.pathExtension))
                }
                self.tabs.filter { $0 == url || $0.path.hasPrefix(inside) }.forEach(self.close)
                self.indexer?.refresh()
            }
        }
    }
}
