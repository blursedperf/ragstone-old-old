import Foundation

enum FileKind: Equatable {
    case note, pdf, audio, video

    init?(_ url: URL) { self.init(ext: url.pathExtension) }

    init?(ext: String) {
        switch ext.lowercased() {
        case "md", "markdown", "mdown", "mkd", "txt": self = .note
        case "pdf": self = .pdf
        case "mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac": self = .audio
        case "mp4", "m4v", "mov": self = .video
        default: return nil
        }
    }
}

/// A line that holds nothing but a link to a PDF, audio or video file:
/// ![[Plan.pdf]], ![[Plan.pdf#page=3]] or ![Label](files/clip.mp4)
struct Embed: Equatable {
    var target: String
    var page: Int?
    var kind: FileKind

    static func parse(_ line: ArraySlice<UInt16>) -> Embed? {
        guard line.count > 6, line.count < 2_000, line.starts(with: [33, 91]) else { return nil } // ![
        let s = String(decoding: line, as: UTF16.self).trimmingCharacters(in: .whitespaces)
        var target: String
        if s.hasPrefix("![["), s.hasSuffix("]]") {
            let inner = s.dropFirst(3).dropLast(2)
            guard !inner.contains("]]"), !inner.contains("[[") else { return nil }
            target = String(inner.prefix { $0 != "|" })
        } else {
            guard s.hasSuffix(")"), let open = s.range(of: "](") else { return nil }
            target = String(s[open.upperBound...].dropLast())
            var depth = 0
            for c in target {
                if c == "(" { depth += 1 } else if c == ")" { depth -= 1 }
                if depth < 0 { return nil }
            }
            if target.hasSuffix("\""), let title = target.range(of: " \"") { target = String(target[..<title.lowerBound]) }
            if target.hasPrefix("<"), target.hasSuffix(">") { target = String(target.dropFirst().dropLast()) }
            target = target.removingPercentEncoding ?? target
        }
        var page: Int?
        if let mark = target.range(of: "#page=", options: .backwards) {
            page = Int(target[mark.upperBound...])
            target = String(target[..<mark.lowerBound])
        }
        target = target.trimmingCharacters(in: .whitespaces)
        guard !target.isEmpty, !target.contains("://"), !target.contains("\0"), !target.hasPrefix("/"),
              let kind = FileKind(ext: (target as NSString).pathExtension), kind != .note else { return nil }
        return Embed(target: target, page: page, kind: kind)
    }

    /// The Markdown for a file, given its path from the notes folder.
    static func markdown(for path: String) -> String {
        guard path.contains(where: { "[]|#^".contains($0) }) else { return "![[\(path)]]" }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "/-_.~")
        return "![](\(path.addingPercentEncoding(withAllowedCharacters: allowed) ?? path))"
    }
}

/// Finds embedded files, and never returns one from outside the notes folder.
final class EmbedResolver {
    private static let searchLimit = 10_000
    let root: URL
    private let realRoot: String?
    private var index: [String: URL]?

    init(root: URL) {
        self.root = root
        realRoot = Self.realPath(root, flags: O_DIRECTORY)
    }

    /// Looks beside the note, then from the top of the folder, then for the name anywhere.
    func resolve(_ target: String, from note: URL) -> URL? {
        for base in [note.deletingLastPathComponent(), root] {
            if let hit = inside(base.appendingPathComponent(target)) { return hit }
        }
        if index == nil { index = search() }
        return index?[(target as NSString).lastPathComponent.lowercased()].flatMap(inside)
    }

    /// Forget where files were, after the folder changes.
    func reset() { index = nil }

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

    private func search() -> [String: URL] {
        var found: [String: URL] = [:]
        let all = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants])
        var seen = 0
        while seen < Self.searchLimit, let url = all?.nextObject() as? URL {
            seen += 1
            guard let kind = FileKind(url), kind != .note else { continue }
            let name = url.lastPathComponent.lowercased()
            if found[name] == nil { found[name] = url }
        }
        return found
    }
}

/// Enough about a file to notice that something else has changed it.
struct Fingerprint: Equatable {
    private let size: Int64, inode: UInt64, seconds: Int, nanoseconds: Int

    init?(_ url: URL) {
        var s = stat()
        guard lstat(url.path, &s) == 0 else { return nil }
        size = Int64(s.st_size)
        inode = s.st_ino
        seconds = s.st_mtimespec.tv_sec
        nanoseconds = s.st_mtimespec.tv_nsec
    }
}
