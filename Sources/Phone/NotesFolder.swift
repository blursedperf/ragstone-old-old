import UIKit

/// The open notes folder: holding on to permission for it, and noticing when something else changes it.
final class NotesFolder: NSObject, NSFilePresenter {
    let root: URL
    private let onChange: () -> Void
    private let hasPermission: Bool
    private var isWaiting = false

    // What NSFilePresenter asks for. Not the main queue, which a save may be holding up.
    var presentedItemURL: URL? { root }
    let presentedItemOperationQueue = OperationQueue()

    init(_ root: URL, onChange: @escaping () -> Void) {
        (self.root, self.onChange) = (root, onChange)
        hasPermission = root.startAccessingSecurityScopedResource()
        super.init()
        presentedItemOperationQueue.maxConcurrentOperationCount = 1
        NSFileCoordinator.addFilePresenter(self)
    }

    func close() {
        NSFileCoordinator.removeFilePresenter(self)
        if hasPermission { root.stopAccessingSecurityScopedResource() }
    }

    func presentedSubitemDidChange(at url: URL) { changed() }
    func presentedSubitemDidAppear(at url: URL) { changed() }
    func presentedSubitem(at old: URL, didMoveTo new: URL) { changed() }
    /// iCloud has set a version aside, though the note itself may be as it was.
    func presentedSubitem(at url: URL, didGain version: NSFileVersion) { changed() }

    /// Many changes that come together lead to one look at the folder.
    private func changed() {
        DispatchQueue.main.async {
            guard !self.isWaiting else { return }
            self.isWaiting = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.isWaiting = false
                self.onChange()
            }
        }
    }

    // MARK: iCloud

    /// Asks for notes that are only in iCloud, so that they can be searched. Other files come when they are opened.
    static func fetchNotes(_ paths: [String], in root: URL) {
        DispatchQueue.global(qos: .utility).async {
            for path in paths {
                let url = root.appendingPathComponent(path, isDirectory: false)
                if Fingerprint(url)?.isOffloaded == true { try? FileManager.default.startDownloadingUbiquitousItem(at: url) }
            }
        }
    }
}
