import Foundation

/// What can be done with a file or folder on the Coffer slab.
extension DrawbridgeSearch {
    /// An empty path is the notes folder itself.
    func actions(forFile path: String) -> DrawbridgeGroup {
        // Asked of the disk, because the index is a moment behind when something has just moved.
        var answer: ObjCBool = false
        _ = FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path, isDirectory: &answer)
        let isFolder = answer.boolValue
        var rows: [DrawbridgeResult] = []
        func add(_ title: String, _ icon: String, _ action: DrawbridgeResult.Action) { rows.append(DrawbridgeResult(title: title, icon: icon, action: action)) }
        if !isFolder { add("Open", "doc.text", .open(path, line: nil)) }
        add(isFolder ? "New Note Here" : "New Note Beside It", "square.and.pencil", .file(.newNote, path))
        add(isFolder ? "New Folder Here…" : "New Folder Beside It…", "folder.badge.plus", .file(.newFolder, path))
        if !path.isEmpty {
            add("Rename…", "pencil", .file(.rename, path))
            add("Move To…", "folder", .show(.moveFile(path)))
            if !isFolder { add(pins.paths.contains(path) ? "Unpin" : "Pin", "pin", .file(.pin, path)) }
            add(hint("Move to Trash", phone: "Delete…"), "trash", .file(.trash, path))
        }
        #if os(macOS)
        add("Show in Finder", "magnifyingglass", .file(.showInFinder, path))
        #endif
        return DrawbridgeGroup(title: path.isEmpty ? root.lastPathComponent : FolderMap.name(path), results: rows)
    }

    /// Every folder it is not in, and that is not inside it.
    func destinations(for path: String) -> DrawbridgeGroup {
        var folders = [""]
        func add(_ folder: FileNode) {
            for node in folder.children where node.isFolder {
                folders.append(String(node.url.path.dropFirst(root.path.count + 1)))
                add(node)
            }
        }
        add(FileNode(url: root, isFolder: true))
        let rows = folders.filter { $0 != FolderMap.folder(path) && $0 != path && !$0.hasPrefix(path + "/") }.map { folder in
            DrawbridgeResult(title: folder.isEmpty ? root.lastPathComponent : folder, icon: folder.isEmpty ? "house" : "folder", action: .moveFile(path, to: folder))
        }
        return DrawbridgeGroup(title: "Move \(FolderMap.name(path)) to", results: rows.isEmpty ? [DrawbridgeResult(title: "There is no other folder.", icon: "info.circle", action: .none)] : rows)
    }
}
