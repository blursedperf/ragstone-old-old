import Foundation

/// Finds the files that notes link to and embed, and never returns one from outside the notes folder.
final class FileFinder {
    private static let searchLimit = 20_000
    let root: URL
    private let realRoot: String?
    /// The properties of every note, for suggesting names and values.
    var properties: () -> [[Property]] = { [] }
    /// The paths of the notes in the templates folder, and what a note says now.
    var templates: () -> [String] = { [] }
    var read: (String) -> String? = { _ in nil }
    /// Every file by its name in lower case. The one nearest the top comes first.
    private var index: [String: [URL]]?

    init(root: URL) {
        self.root = root
        realRoot = Self.realPath(root, flags: O_DIRECTORY)
    }

    /// Looks beside the note, then from the top of the folder, then for the name anywhere.
    func resolve(_ target: String, from note: URL) -> URL? {
        for base in [note.deletingLastPathComponent(), root] {
            if let hit = inside(base.appendingPathComponent(target)) { return hit }
        }
        if index == nil { index = Self.search(root) }
        return index?[(target as NSString).lastPathComponent.lowercased()]?.first.flatMap(inside)
    }

    /// Finds what a [[link]] names. A note's extension can be left out.
    func resolveLink(_ name: String, from note: URL) -> URL? {
        guard !name.isEmpty else { return nil }
        if FileKind(ext: (name as NSString).pathExtension) != nil, let hit = resolve(name, from: note) { return hit }
        for ext in FileKind.noteExtensions {
            if let hit = resolve(name + "." + ext, from: note) { return hit }
        }
        return nil
    }

    /// Searches the folder again without holding up the app, then calls `done` on the main thread.
    func refresh(then done: @escaping () -> Void) {
        let root = root
        DispatchQueue.global(qos: .userInitiated).async {
            let found = Self.search(root)
            DispatchQueue.main.async {
                self.index = found
                done()
            }
        }
    }

    /// Every note, PDF and media file, by path from the top.
    static func paths(in root: URL) -> [String] {
        search(root).values.flatMap { $0 }.map { String($0.path.dropFirst(root.path.count + 1)) }.sorted()
    }

    /// What to write in a link to each file: its name, or its path if the name is not unique.
    func linkNames() -> [String] {
        if index == nil { index = Self.search(root) }
        let paths = (index ?? [:]).values.flatMap { $0 }.map { String($0.path.dropFirst(root.path.count + 1)) }
        let short = { (path: String) in FileKind(ext: (path as NSString).pathExtension) == .note ? (path as NSString).deletingPathExtension : path }
        let base = { (path: String) in (short(path) as NSString).lastPathComponent }
        let uses = Dictionary(paths.map { (base($0).lowercased(), 1) }, uniquingKeysWith: +)
        return paths.map { uses[base($0).lowercased()] == 1 ? base($0) : short($0) }
            .filter { !$0.contains(where: { "[]|#".contains($0) }) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// The paths of the databases.
    func databases() -> [String] {
        if index == nil { index = Self.search(root) }
        return (index ?? [:]).filter { $0.key.hasSuffix(".base") }.values.flatMap { $0 }.map { String($0.path.dropFirst(root.path.count + 1)) }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Makes a folder inside this one, and refuses if any step along the way leads outside.
    func makeFolder(_ names: [String]) throws -> URL {
        var folder = root
        for name in names {
            folder.appendPathComponent(try NoteIO.validName(name), isDirectory: true)
            if mkdir(folder.path, 0o755) != 0, errno != EEXIST { throw NoteError.system(errno) }
            guard let realRoot, Self.realPath(folder, flags: O_DIRECTORY | O_NOFOLLOW)?.hasPrefix(realRoot + "/") == true else { throw NoteError.badName }
        }
        return folder
    }

    /// The file at a path from the top of the notes folder.
    func file(at path: String) -> URL? { path.isEmpty ? nil : inside(root.appendingPathComponent(path)) }

    /// The folder at a path from the top of the notes folder.
    func folder(at path: String) -> URL? {
        let url = root.appendingPathComponent(path, isDirectory: true)
        guard !path.isEmpty, let realRoot, Self.realPath(url, flags: O_DIRECTORY | O_NOFOLLOW)?.hasPrefix(realRoot + "/") == true else { return nil }
        return url
    }

    /// The path of `url` from the notes folder, or nil if it is elsewhere.
    func relativePath(_ url: URL) -> String? {
        inside(url).map { String($0.path.dropFirst(root.path.count + 1)) }
    }

    /// Asks the system where the opened file really is, so neither ".." nor a
    /// symbolic link anywhere in the path can lead outside.
    private func inside(_ url: URL) -> URL? {
        guard let realRoot, let real = Self.realPath(url, flags: O_NOFOLLOW), real.hasPrefix(realRoot + "/") else { return nil }
        return root.appendingPathComponent(String(real.dropFirst(realRoot.count + 1)), isDirectory: false)
    }

    private static func realPath(_ url: URL, flags: Int32) -> String? {
        let fd = open(url.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC | flags)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == (flags & O_DIRECTORY != 0 ? S_IFDIR : S_IFREG) else { return nil }
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fcntl(fd, F_GETPATH, &path) == 0 else { return nil }
        return String(cString: path)
    }

    private static func search(_ root: URL) -> [String: [URL]] {
        var found: [String: [URL]] = [:]
        let all = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants])
        var seen = 0
        while seen < searchLimit, let url = all?.nextObject() as? URL {
            seen += 1
            // The system may spell the folder's own path differently, so keep only what follows it.
            guard FileKind(url) != nil, let level = all?.level else { continue }
            let path = url.pathComponents.suffix(level).joined(separator: "/")
            found[url.lastPathComponent.lowercased(), default: []].append(root.appendingPathComponent(path, isDirectory: false))
        }
        return found.mapValues { $0.sorted { ($0.pathComponents.count, $0.path) < ($1.pathComponents.count, $1.path) } }
    }
}

/// Enough about a file to notice that something else has changed it.
struct Fingerprint: Equatable {
    private let size: Int64, inode: UInt64, seconds: Int, nanoseconds: Int
    private let birth: Int
    /// Its contents are only in iCloud.
    let isOffloaded: Bool

    init?(_ url: URL) {
        var s = stat()
        guard lstat(url.path, &s) == 0 else { return nil }
        size = Int64(s.st_size)
        isOffloaded = s.st_flags & UInt32(SF_DATALESS) != 0
        inode = s.st_ino
        birth = s.st_birthtimespec.tv_sec
        seconds = s.st_mtimespec.tv_sec
        nanoseconds = s.st_mtimespec.tv_nsec
    }

    var bytes: Int { Int(size) }
    var modified: Date { Date(timeIntervalSince1970: Double(seconds)) }
    var created: Date { Date(timeIntervalSince1970: Double(birth)) }
}
