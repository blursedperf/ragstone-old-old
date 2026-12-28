import Foundation

/// Making and moving files, always inside the notes folder.
extension FileFinder {
    /// Makes an empty note beside another one, or by its path from the top folder.
    func makeNote(_ name: String, beside note: URL) throws -> URL {
        var parts = name.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        var file = try NoteIO.validName(parts.removeLast())
        if FileKind(ext: (file as NSString).pathExtension) != .note { file += ".md" }
        let url = try (parts.isEmpty ? note.deletingLastPathComponent() : makeFolder(parts)).appendingPathComponent(file)
        try Data().write(to: url, options: .withoutOverwriting)
        return url
    }

    /// The path of a day's note, which is made if it is not there. `text` reads the template.
    func makeNote(for day: Day, text: (String) -> String?) throws -> String {
        let path = DailyNote.path(day)
        guard file(at: path) == nil else { return path }
        var parts = path.split(separator: "/").map(String.init)
        let name = parts.removeLast(), folder = try makeFolder(parts), template = DailyNote.style.template
        try Data(DailyNote.new(day, from: template.isEmpty ? nil : text(template)).utf8).write(to: folder.appendingPathComponent(name), options: .withoutOverwriting)
        return path
    }

    /// Where a file or folder would be with another name. The kind of file stays the same.
    static func renamed(_ url: URL, to raw: String) throws -> URL {
        var name = try NoteIO.validName(raw)
        if !url.hasDirectoryPath, FileKind(ext: (name as NSString).pathExtension) != FileKind(url) { name += "." + url.pathExtension }
        return url.deletingLastPathComponent().appendingPathComponent(name, isDirectory: url.hasDirectoryPath)
    }

    static func move(_ old: URL, to new: URL) throws {
        // RENAME_EXCL refuses to replace an existing item, with no gap between check and move.
        // A change of letter case alone finds itself on a case-insensitive disk, so allow that.
        let sameItem = new.path.lowercased() == old.path.lowercased()
        guard renamex_np(old.path, new.path, sameItem ? 0 : UInt32(RENAME_EXCL)) == 0 else { throw errno == EEXIST ? NoteError.exists : NoteError.system(errno) }
    }
}
