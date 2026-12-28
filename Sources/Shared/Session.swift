import Foundation

/// Remembers which tabs were open and in which panes, so that they come back at launch. Only their
/// files’ paths within the notes folder are kept, inside the app's own container.
struct Session {
    static var defaults = UserDefaults.standard
    private static let key = "openTabs"
    /// The same for the folders open before this one, by their paths.
    private static let othersKey = "otherTabs"

    struct Pane {
        var items: [TabItem]
        var selected: TabItem?
        var isLooseleaf = false
    }

    var tree: PaneTree
    var panes: [Int: Pane]
    var active: Int

    /// How the planner is saved. No path from the top of the folder starts with a slash.
    private static let planner = "/planner"

    /// As saved, with paths from the top of the notes folder.
    private struct Saved: Codable {
        struct Pane: Codable {
            var files: [String]
            var selected: String
            var isLooseleaf: Bool?
        }
        var tree: PaneTree
        var panes: [Int: Pane]
        var active: Int
    }

    func save(for folder: URL) {
        let inside = folder.path + "/"
        let path = { (item: TabItem) -> String? in
            guard let file = item.file else { return Self.planner }
            return file.path.hasPrefix(inside) ? String(file.path.dropFirst(inside.count)) : nil
        }
        let saved = Saved(tree: tree, panes: panes.mapValues { Saved.Pane(files: $0.items.compactMap(path), selected: $0.selected.flatMap(path) ?? "", isLooseleaf: $0.isLooseleaf) }, active: active)
        guard let layout = try? JSONEncoder().encode(saved) else { return }
        if let last = Self.defaults.dictionary(forKey: Self.key), let path = last["folder"] as? String, path != folder.path {
            var others = Self.defaults.dictionary(forKey: Self.othersKey) ?? [:]
            others[path] = last["layout"]
            others[folder.path] = nil
            Self.defaults.set(others, forKey: Self.othersKey)
        }
        Self.defaults.set(["folder": folder.path, "layout": layout] as [String: Any], forKey: Self.key)
    }

    /// Forgets what was open in a folder that is not open now.
    static func forget(folder path: String) {
        var others = defaults.dictionary(forKey: othersKey) ?? [:]
        others[path] = nil
        defaults.set(others, forKey: othersKey)
    }

    /// What was open in this folder. Files that have gone, or are not inside it, are left out, and so
    /// are panes with none.
    static func load(_ finder: FileFinder) -> Session? {
        let path = finder.root.path, last = defaults.dictionary(forKey: key)
        let other = defaults.dictionary(forKey: othersKey)?[path].map { ["layout": $0] }
        guard let dictionary = last?["folder"] as? String == path ? last : other else { return nil }
        var saved: Saved
        if let layout = dictionary["layout"] as? Data {
            guard let read = try? JSONDecoder().decode(Saved.self, from: layout), read.tree.isSound else { return nil }
            saved = read
        } else if let files = dictionary["files"] as? [String] { // From before there were panes.
            saved = Saved(tree: .pane(1), panes: [1: .init(files: files, selected: dictionary["selected"] as? String ?? "")], active: 1)
        } else { return nil }

        let item = { (path: String) -> TabItem? in
            if path == planner { return .planner }
            return finder.file(at: path).flatMap { FileKind($0) == nil ? nil : .file($0) }
        }
        var panes: [Int: Pane] = [:], tree = saved.tree
        for id in saved.tree.ids {
            var seen = Set<TabItem>()
            let items = (saved.panes[id]?.files ?? []).compactMap(item).filter { seen.insert($0).inserted }
            guard !items.isEmpty else {
                guard let rest = tree.removing(id) else { return nil }
                tree = rest
                continue
            }
            panes[id] = Pane(items: items, selected: saved.panes[id].flatMap { item($0.selected) }, isLooseleaf: saved.panes[id]?.isLooseleaf ?? false)
        }
        return Session(tree: tree, panes: panes, active: panes[saved.active] == nil ? tree.ids[0] : saved.active)
    }
}
