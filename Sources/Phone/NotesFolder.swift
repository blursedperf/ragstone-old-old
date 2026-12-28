import UIKit

/// The notes folder: remembering permission for it, and noticing when something else changes it.
final class NotesFolder: NSObject, NSFilePresenter {
    private static let key = "folderBookmark"
    /// Stands for the folder the app keeps for itself, whose full path can change between launches.
    private static let own = Data("own".utf8)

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

    // MARK: Which folder

    /// The folder from last time, if it is still there and still allowed.
    static func last() -> URL? {
        guard let saved = UserDefaults.standard.data(forKey: key) else { return nil }
        if saved == own { return try? ownFolder() }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: saved, options: .withoutUI, bookmarkDataIsStale: &isStale) else { return nil }
        if isStale { try? remember(url) }
        return url
    }

    static func remember(_ url: URL) throws {
        let hasPermission = url.startAccessingSecurityScopedResource()
        defer { if hasPermission { url.stopAccessingSecurityScopedResource() } }
        UserDefaults.standard.set(try url.bookmarkData(), forKey: key)
    }

    /// A folder on this phone, which the Files app shows under Ragstone.
    static func useOwn() throws -> URL {
        let url = try ownFolder()
        UserDefaults.standard.set(own, forKey: key)
        return url
    }

    private static func ownFolder() throws -> URL {
        let url = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("Notes", isDirectory: true)
        guard !FileManager.default.fileExists(atPath: url.path) else { return url }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try Data(welcome.utf8).write(to: url.appendingPathComponent("Welcome.md"))
        return url
    }

    private static let welcome = """
    # Welcome to Ragstone

    This is an ordinary **Markdown** file, in a folder on this phone. Marks such as *these* show only beside the caret.

    - [ ] Tap a box to check off a task
    - Tap the Drawbridge at the bottom to find notes, or to make one
    - Write [[A new note]] and tap it, and Ragstone offers to make it

    > Nothing you write leaves this phone, unless the folder is one that iCloud Drive keeps.

    """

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
