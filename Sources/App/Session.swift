import Foundation

/// Remembers which files were open, so that they come back at launch. Only their paths
/// within the notes folder are kept, inside the app's own container.
struct Session {
    static var defaults = UserDefaults.standard
    private static let key = "openTabs"

    var files: [URL]
    var selected: URL?

    func save(for folder: URL) {
        let inside = folder.path + "/"
        let path = { (file: URL) in file.path.hasPrefix(inside) ? String(file.path.dropFirst(inside.count)) : nil }
        Self.defaults.set([
            "folder": folder.path,
            "files": files.compactMap(path),
            "selected": selected.flatMap(path) ?? "",
        ] as [String: Any], forKey: Self.key)
    }

    /// What was open in this folder. Files that have gone, or are not inside it, are left out.
    static func load(_ finder: FileFinder) -> Session? {
        guard let saved = defaults.dictionary(forKey: key), saved["folder"] as? String == finder.root.path,
              let paths = saved["files"] as? [String] else { return nil }
        let files = paths.compactMap(finder.file(at:)).filter { FileKind($0) != nil }
        guard !files.isEmpty else { return nil }
        return Session(files: files, selected: (saved["selected"] as? String).flatMap(finder.file(at:)))
    }
}
