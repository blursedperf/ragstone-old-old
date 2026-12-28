import Foundation

/// A list of the files in the notes folder, by path from its top. It answers what a link leads
/// to by the same rules as FileFinder but without the disk, so it can also answer for the
/// folder as it was before something moved.
struct FolderMap {
    /// Real spelling by lower-case path.
    private var files: [String: String] = [:]
    /// The path nearest the top for each lower-case name.
    private var nearest: [String: String] = [:]

    init(_ paths: [String]) {
        for path in paths {
            files[path.lowercased()] = path
            let name = Self.name(path).lowercased()
            if let other = nearest[name], !Self.isNearer(path, other) { continue }
            nearest[name] = path
        }
    }

    private static func isNearer(_ a: String, _ b: String) -> Bool {
        let (x, y) = (a.components(separatedBy: "/").count, b.components(separatedBy: "/").count)
        return (x, a) < (y, b)
    }

    static func name(_ path: String) -> String { (path as NSString).lastPathComponent }
    static func folder(_ path: String) -> String { (path as NSString).deletingLastPathComponent }

    /// Joins a folder and a path, working out "..". Nil if it leads out of the notes folder.
    static func join(_ folder: String, _ path: String) -> String? {
        var parts: [Substring] = []
        for part in (folder + "/" + path).split(separator: "/") where part != "." {
            if part != ".." { parts.append(part) } else if parts.popLast() == nil { return nil }
        }
        return parts.joined(separator: "/")
    }

    /// The way from a folder to a file, going up with ".." where it must.
    static func relative(_ path: String, from folder: String) -> String {
        let from = folder.split(separator: "/"), to = path.split(separator: "/")
        let shared = zip(from, to).prefix { $0 == $1 }.count
        return (Array(repeating: "..", count: from.count - shared) + to.dropFirst(shared)).joined(separator: "/")
    }

    /// The file an embed names. `byPath` leaves out searching other folders for the name.
    func resolve(_ target: String, from note: String, byPath: Bool = false) -> String? {
        for folder in [Self.folder(note), ""] {
            if let path = Self.join(folder, target), let hit = files[path.lowercased()] { return hit }
        }
        return byPath ? nil : nearest[Self.name(target).lowercased()]
    }

    /// The file a [[link]] names. A note's extension can be left out.
    func resolveLink(_ name: String, from note: String, byPath: Bool = false) -> String? {
        guard !name.isEmpty else { return nil }
        if FileKind(ext: (name as NSString).pathExtension) != nil, let hit = resolve(name, from: note, byPath: byPath) { return hit }
        for ext in FileKind.noteExtensions {
            if let hit = resolve(name + "." + ext, from: note, byPath: byPath) { return hit }
        }
        return nil
    }
}

/// A file or folder that got a new path from the top of the notes folder.
struct Move {
    var old: String
    var new: String

    func after(_ path: String) -> String { Self.swap(path, old, new) }
    func before(_ path: String) -> String { Self.swap(path, new, old) }

    private static func swap(_ path: String, _ from: String, _ to: String) -> String {
        if path == from { return to }
        return path.hasPrefix(from + "/") ? to + path.dropFirst(from.count) : path
    }
}
