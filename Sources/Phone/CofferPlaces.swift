import Foundation

/// Where the phone's Coffers are: in Ragstone's own folder in iCloud Drive, on the phone, or anywhere else that was chosen.
enum CofferPlaces {
    private static let container = "iCloud.io.github.blursedperf.ragstone", oldKey = "folderBookmark"
    static let inCloud = "iCloud Drive/Ragstone", onPhone = "On My iPhone/Ragstone"
    static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    /// Ragstone's folder in iCloud Drive, once it has been looked for. Nil if iCloud Drive is off.
    static var cloud: URL?

    /// Finds the iCloud folder, and any Coffers made on another device. The phone can take a moment over it.
    static func look(_ done: @escaping () -> Void) {
        let known = cloud
        DispatchQueue.global(qos: .userInitiated).async {
            var folder = known
            if folder == nil, let top = FileManager.default.url(forUbiquityContainerIdentifier: container) {
                folder = top.appendingPathComponent("Documents", isDirectory: true)
                try? FileManager.default.createDirectory(at: folder!, withIntermediateDirectories: true)
            }
            let found = (folder.map(names) ?? []).map(cloudCoffer) + names(in: documents).map(phoneCoffer)
            DispatchQueue.main.async {
                cloud = folder
                Coffers.found(found)
                done()
            }
        }
    }

    private static func names(in folder: URL) -> [String] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        return all.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }.map(\.lastPathComponent).sorted()
    }

    private static func cloudCoffer(_ name: String) -> Coffer { Coffer(name: name, place: inCloud + "/" + name, link: .inCloud(name)) }
    private static func phoneCoffer(_ name: String) -> Coffer { Coffer(name: name, place: onPhone + "/" + name, link: .onPhone(name)) }

    // MARK: Opening

    /// The folder, if it is still there and still allowed.
    static func open(_ coffer: Coffer) -> (url: URL, coffer: Coffer)? {
        switch coffer.link {
        case .inCloud(let name): return cloud.flatMap { inside($0, name) }.map { ($0, coffer) }
        case .onPhone(let name): return inside(documents, name).map { ($0, coffer) }
        case .bookmark(let data):
            var isStale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: .withoutUI, bookmarkDataIsStale: &isStale) else { return nil }
            // It may have been renamed or moved, or its permission may need renewing.
            guard isStale || url.lastPathComponent != coffer.name, let new = try? chosen(url) else { return (url, coffer) }
            if new.place != coffer.place { Coffers.forget(coffer.place) }
            return (url, new)
        }
    }

    private static func inside(_ folder: URL, _ name: String) -> URL? {
        let url = folder.appendingPathComponent(name, isDirectory: true)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// One picked in Files.
    static func chosen(_ url: URL) throws -> Coffer {
        let hasPermission = url.startAccessingSecurityScopedResource()
        defer { if hasPermission { url.stopAccessingSecurityScopedResource() } }
        return Coffer(name: url.lastPathComponent, place: place(of: url), link: .bookmark(try url.bookmarkData()))
    }

    static func place(of url: URL) -> String {
        // The phone writes the same path both with and without this.
        let short = { (path: String) in path.hasPrefix("/private/") ? String(path.dropFirst(8)) : path }
        let words = Coffers.words(short(url.path), home: "", phone: short(documents.path))
        return words.hasPrefix("/") ? "…/" + url.pathComponents.suffix(2).joined(separator: "/") : words
    }

    // MARK: Making

    /// In iCloud Drive, or on this phone.
    static func make(_ typed: String, inCloud isCloud: Bool, withWelcome: Bool = false) throws -> Coffer {
        guard let folder = isCloud ? cloud : documents else { throw CofferError.noCloud }
        let base = try NoteIO.validName(typed)
        var name = base, n = 2
        while FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) { name = "\(base) \(n)"; n += 1 }
        let url = folder.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        if withWelcome { try Data(welcome.utf8).write(to: url.appendingPathComponent("Welcome.md")) }
        return isCloud ? cloudCoffer(name) : phoneCoffer(name)
    }

    enum CofferError: LocalizedError {
        case noCloud
        var errorDescription: String? { "iCloud Drive is off. Turn it on in the Settings app, or keep the Coffer on this iPhone." }
    }

    private static let welcome = """
    # Welcome to Ragstone

    This is an ordinary **Markdown** file. The folder it is in is called a *Coffer*. Marks such as these show only beside the caret.

    - [ ] Tap a box to check off a task
    - Tap the Drawbridge at the bottom to find notes, or to make one
    - Tap the Coffer’s name at the top to switch to another, or to make one
    - Write [[A new note]] and tap it, and Ragstone offers to make it

    > Ragstone itself sends nothing anywhere. If your Coffer is in iCloud Drive, your phone keeps it in step with your other devices.

    """

    /// Takes in the one folder that was remembered before there were Coffers.
    static func bringOld() {
        let defaults = UserDefaults.standard
        guard Coffers.all.isEmpty, let saved = defaults.data(forKey: oldKey) else { return }
        var isStale = false
        if saved == Data("own".utf8) {
            Coffers.opened(phoneCoffer("Notes"))
        } else if let url = try? URL(resolvingBookmarkData: saved, options: .withoutUI, bookmarkDataIsStale: &isStale) {
            Coffers.opened(Coffer(name: url.lastPathComponent, place: place(of: url), link: .bookmark(saved)))
        }
        defaults.removeObject(forKey: oldKey)
    }
}
