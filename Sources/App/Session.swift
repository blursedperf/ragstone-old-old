import Foundation

/// Remembers which files were open and in which panes, so that they come back at launch. Only their
/// paths within the notes folder are kept, inside the app's own container.
struct Session {
    static var defaults = UserDefaults.standard
    private static let key = "openTabs"

    struct Pane {
        var files: [URL]
        var selected: URL?
    }

    var tree: PaneTree
    var panes: [Int: Pane]
    var active: Int

    /// As saved, with paths from the top of the notes folder.
    private struct Saved: Codable {
        struct Pane: Codable {
            var files: [String]
            var selected: String
        }
        var tree: PaneTree
        var panes: [Int: Pane]
        var active: Int
    }

    func save(for folder: URL) {
        let inside = folder.path + "/"
        let path = { (file: URL) in file.path.hasPrefix(inside) ? String(file.path.dropFirst(inside.count)) : nil }
        let saved = Saved(tree: tree, panes: panes.mapValues { Saved.Pane(files: $0.files.compactMap(path), selected: $0.selected.flatMap(path) ?? "") }, active: active)
        guard let layout = try? JSONEncoder().encode(saved) else { return }
        Self.defaults.set(["folder": folder.path, "layout": layout] as [String: Any], forKey: Self.key)
    }

    /// What was open in this folder. Files that have gone, or are not inside it, are left out, and so
    /// are panes with none.
    static func load(_ finder: FileFinder) -> Session? {
        guard let dictionary = defaults.dictionary(forKey: key), dictionary["folder"] as? String == finder.root.path else { return nil }
        var saved: Saved
        if let layout = dictionary["layout"] as? Data {
            guard let read = try? JSONDecoder().decode(Saved.self, from: layout), read.tree.isSound else { return nil }
            saved = read
        } else if let files = dictionary["files"] as? [String] { // From before there were panes.
            saved = Saved(tree: .pane(1), panes: [1: .init(files: files, selected: dictionary["selected"] as? String ?? "")], active: 1)
        } else { return nil }

        var panes: [Int: Pane] = [:], tree = saved.tree
        for id in saved.tree.ids {
            var seen = Set<URL>()
            let files = (saved.panes[id]?.files ?? []).compactMap(finder.file(at:)).filter { FileKind($0) != nil && seen.insert($0).inserted }
            guard !files.isEmpty else {
                guard let rest = tree.removing(id) else { return nil }
                tree = rest
                continue
            }
            panes[id] = Pane(files: files, selected: saved.panes[id].flatMap { finder.file(at: $0.selected) })
        }
        return Session(tree: tree, panes: panes, active: panes[saved.active] == nil ? tree.ids[0] : saved.active)
    }
}
