import AppKit

/// Asks for the notes folder, and remembers permission for that one folder
/// inside the app's own container.
enum FolderAccess {
    private static let key = "folderBookmark"

    static func choose(in window: NSWindow, then use: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Choose the folder that holds your notes."
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            remember(url)
            use(url)
        }
    }

    /// The folder from last time, if it is still there and still allowed.
    static func reopen() -> URL? {
        guard let bookmark = UserDefaults.standard.data(forKey: key) else { return nil }
        var stale = false
        // Without UI or mounting, so a bookmark can never cause a network volume to be contacted.
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI, .withoutMounting],
                                 bookmarkDataIsStale: &stale), url.startAccessingSecurityScopedResource() else { return nil }
        if stale { remember(url) }
        return url
    }

    private static func remember(_ url: URL) {
        if let bookmark = try? url.bookmarkData(options: .withSecurityScope) { UserDefaults.standard.set(bookmark, forKey: key) }
    }
}
