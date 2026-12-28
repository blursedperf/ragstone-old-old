import Foundation

enum NoteError: LocalizedError, Equatable {
    case missing, notRegularFile, tooLarge, notText, notPDF, cannotWritePDF, badName, exists, system(Int32)

    var errorDescription: String? {
        switch self {
        case .missing: "The file no longer exists."
        case .notRegularFile: "This is not an ordinary file, so it was not opened."
        case .tooLarge: "This file is too large, so it was not opened."
        case .notText: "This file is not UTF-8 text. It was not opened, to avoid damaging it."
        case .notPDF: "This file is damaged or is not a PDF."
        case .cannotWritePDF: "The marked-up PDF could not be produced. The file on disk has not been changed."
        case .badName: "That name can’t be used. Names can’t be empty, start with a dot, or contain a slash or colon."
        case .exists: "An item with that name already exists."
        case .system(let code): String(cString: strerror(code))
        }
    }
}

enum NoteIO {
    static let maxBytes = 5 * 1024 * 1024
    static let maxPDFBytes = 300 * 1024 * 1024

    /// Reads a file without following a symbolic link at its path and without
    /// blocking on pipes or devices.
    static func readData(_ url: URL, limit: Int = .max) throws -> Data {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else {
            switch errno {
            case ENOENT: throw NoteError.missing
            case ELOOP: throw NoteError.notRegularFile
            default: throw NoteError.system(errno)
            }
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw NoteError.system(errno) }
        guard info.st_mode & S_IFMT == S_IFREG else { throw NoteError.notRegularFile }
        guard info.st_size <= limit else { throw NoteError.tooLarge }
        return try handle.readToEnd() ?? Data()
    }

    static func read(_ url: URL) throws -> (text: String, data: Data) {
        let data = try readData(url, limit: maxBytes)
        guard !data.contains(0), let text = String(validating: data, as: UTF8.self) else { throw NoteError.notText }
        return (text, data)
    }

    /// Writes to a temporary file and swaps it in, so a crash cannot leave half a note. The new file keeps the date the
    /// old one was made.
    static func write(_ data: Data, to url: URL) throws {
        let made = try? FileManager.default.attributesOfItem(atPath: url.path)[.creationDate] as? Date
        try coordinated(url) { try data.write(to: $0, options: .atomic) }
        if let made { try? FileManager.default.setAttributes([.creationDate: made], ofItemAtPath: url.path) }
    }

    /// On a phone, iCloud may be in the middle of changing the file, so the system is asked for a turn.
    private static func coordinated(_ url: URL, _ work: (URL) throws -> Void) throws {
        #if os(iOS)
        var refused: NSError?, failure: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &refused) { place in
            do { try work(place) } catch { failure = error }
        }
        if let error = refused ?? failure { throw error }
        #else
        try work(url)
        #endif
    }

    static func validName(_ raw: String) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.hasPrefix("."), name.utf8.count <= 240,
              !name.contains(where: { $0 == "/" || $0 == ":" || $0 == "\0" || $0.isNewline }) else { throw NoteError.badName }
        return name
    }

    /// "Untitled", "Untitled 2", … whichever is free.
    static func freeURL(in folder: URL, base: String, ext: String?) -> URL {
        var n = 1
        while true {
            var url = folder.appendingPathComponent(n == 1 ? base : "\(base) \(n)")
            if let ext { url.appendPathExtension(ext) }
            var info = stat()
            if lstat(url.path, &info) != 0 { return url }
            n += 1
        }
    }
}

/// A file or folder. Folders list their contents only when first asked.
final class FileNode: NSObject {
    private(set) var url: URL
    let isFolder: Bool
    private(set) var loaded: [FileNode]?

    init(url: URL, isFolder: Bool) {
        self.url = url
        self.isFolder = isFolder
    }

    var name: String { url.lastPathComponent }
    /// Nil for a folder.
    var kind: FileKind? { isFolder ? nil : FileKind(url) }
    /// Notes and databases are shown without their extension. Other files keep it.
    var title: String { kind?.isTitled == true ? url.deletingPathExtension().lastPathComponent : name }

    var children: [FileNode] {
        if loaded == nil { loaded = list() }
        return loaded ?? []
    }

    private func list() -> [FileNode] {
        guard isFolder else { return [] }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
        let items = (try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []
        return items.compactMap { item -> FileNode? in
            // Symbolic links are left out: they can point outside the chosen folder.
            guard let v = try? item.resourceValues(forKeys: keys), v.isSymbolicLink != true, v.isPackage != true else { return nil }
            let folder = v.isDirectory == true
            guard folder || FileKind(item) != nil else { return nil }
            return FileNode(url: url.appendingPathComponent(item.lastPathComponent, isDirectory: folder), isFolder: folder)
        }.sorted {
            if $0.isFolder != $1.isFolder { return $0.isFolder }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}
