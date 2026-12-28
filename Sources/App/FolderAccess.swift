import AppKit

/// Asks for notes folders, and keeps permission for each inside the app's own container.
enum FolderAccess {
    private static let oldKey = "folderBookmark"
    /// Not the app's container, which stands in for it.
    static let home = getpwuid(getuid()).flatMap { String(validatingUTF8: $0.pointee.pw_dir) } ?? NSHomeDirectory()
    /// The iPhone app's folder in iCloud Drive. The panels start there, and only show it if it exists.
    private static let phoneFolder = URL(fileURLWithPath: home + "/Library/Mobile Documents/iCloud~io~github~blursedperf~ragstone/Documents", isDirectory: true)

    static func place(of url: URL) -> String { Coffers.words(url.path, home: home) }

    /// The other way about.
    static func path(of place: String) -> String {
        for (words, start) in [("iCloud Drive/Ragstone/", phoneFolder.path + "/"), ("iCloud Drive/", home + "/Library/Mobile Documents/com~apple~CloudDocs/"), ("~/", home + "/")] where place.hasPrefix(words) {
            return start + place.dropFirst(words.count)
        }
        return place
    }

    static func choose(in window: NSWindow, then use: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Open"
        panel.message = "Choose a folder of notes to open as a Coffer. Ragstone on your iPhone keeps its own in iCloud Drive › Ragstone."
        if Coffers.all.isEmpty { panel.directoryURL = phoneFolder }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            remember(url)
            use(url)
        }
    }

    static func make(in window: NSWindow, then use: @escaping (Result<URL, Error>) -> Void) {
        let panel = NSSavePanel()
        panel.prompt = "Make"
        panel.nameFieldLabel = "Name:"
        panel.message = "A Coffer is an ordinary folder. Make it in iCloud Drive › Ragstone to have it on your iPhone too."
        panel.directoryURL = phoneFolder
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            use(Result {
                // Never over something that is there, whatever the panel was told.
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
                let folder = URL(fileURLWithPath: url.path, isDirectory: true)
                remember(folder)
                return folder
            })
        }
    }

    /// The folder, if it is still there and still allowed.
    static func open(_ coffer: Coffer) -> URL? {
        guard case .bookmark(let bookmark) = coffer.link else { return nil }
        var stale = false
        // Without UI or mounting, so a bookmark can never cause a network volume to be contacted.
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI, .withoutMounting],
                                 bookmarkDataIsStale: &stale), url.startAccessingSecurityScopedResource() else { return nil }
        // It may have been renamed or moved.
        if stale || place(of: url) != coffer.place { Coffers.forget(coffer.place); remember(url) } else { Coffers.opened(coffer) }
        return url
    }

    /// The Coffer from last time.
    static func reopen() -> URL? {
        if Coffers.all.isEmpty, let old = UserDefaults.standard.data(forKey: oldKey) {
            // From before there could be more than one.
            Coffers.opened(Coffer(name: "", place: "", link: .bookmark(old)))
        }
        guard let url = Coffers.all.first.flatMap(open) else { return nil }
        UserDefaults.standard.removeObject(forKey: oldKey)
        return url
    }

    private static func remember(_ url: URL) {
        guard let bookmark = try? url.bookmarkData(options: .withSecurityScope) else { return }
        Coffers.opened(Coffer(name: url.lastPathComponent, place: place(of: url), link: .bookmark(bookmark)))
    }
}
