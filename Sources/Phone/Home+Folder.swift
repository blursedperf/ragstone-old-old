import UIKit
import UniformTypeIdentifiers

/// Choosing the notes folder, and keeping up with it.
extension Home: UIDocumentPickerDelegate {
    func chooseFolder() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.delegate = self
        front.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        attempt {
            try NotesFolder.remember(url)
            use(url)
        }
    }

    func useOwnFolder() { attempt { use(try NotesFolder.useOwn()) } }

    func use(_ url: URL) {
        settle { [self] in
            folder?.close()
            (tabs, pages, shown, history) = ([], [:], nil, History())
            let folder = NotesFolder(url) { [weak self] in self?.lookAgain() }, finder = FileFinder(root: url), indexer = Indexer(root: url)
            (self.folder, self.finder, self.indexer) = (folder, finder, indexer)
            pins.use(folder: url.path)
            usage.use(folder: url.path)
            FolderSettings.use(folder: url.path)
            PlannerSettings.apply()
            indexer.onChange = { [weak self] in self?.indexChanged() }
            indexer.refresh()
            restoreTabs()
            update()
        }
    }

    private func indexChanged() {
        guard let finder, let indexer else { return }
        NotesFolder.fetchNotes(Array(indexer.index.notes.keys), in: finder.root)
        finder.refresh { [weak self] in
            guard let self, self.finder === finder else { return }
            self.linkNames = finder.linkNames()
            self.pages.values.filter(\.isViewLoaded).forEach { $0.diskChanged() }
        }
        excerpts.forget()
        drawbridge?.refresh()
    }

    /// Something may have changed the folder while the app was not looking.
    func lookAgain() {
        indexer?.refresh()
        pages.values.filter(\.isViewLoaded).forEach { $0.diskChanged() }
    }

    // MARK: Paths

    func path(_ url: URL) -> String? { finder.map { String(url.path.dropFirst($0.root.path.count + 1)) } }

    /// A file or folder, by its path from the top. Refuses one that leads outside.
    func url(_ path: String) -> URL? {
        guard let finder else { return nil }
        return path.isEmpty ? finder.root : finder.file(at: path) ?? finder.folder(at: path)
    }

    /// A note's text as it is on its page, or else on disk. Nil if it is only in iCloud.
    func text(of path: String) -> String? {
        guard let file = finder?.file(at: path) else { return nil }
        if let note = pages[file] as? NotePage, note.isLoaded { return note.text.text }
        if Fingerprint(file)?.isOffloaded == true { return nil }
        return try? NoteIO.read(file).text
    }

    func attempt(_ work: () throws -> Void) {
        do { try work() } catch { tell(error.localizedDescription) }
    }
}
