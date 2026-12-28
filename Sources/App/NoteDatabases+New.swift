import AppKit

/// Databases put into a note.
extension EditorController {
    /// The notes in this note's folder.
    var newDatabase: Database {
        let folder = note.flatMap { finder?.relativePath($0) }.map(FolderMap.folder) ?? ""
        return folder.isEmpty ? Database() : Database(filters: ["file.inFolder(\(DatabaseTest.quoted(folder)))"], view: DatabaseView(name: "Table"))
    }

    /// Embeds the one at a path, or writes a new one in the note.
    func insertDatabase(_ path: String?) {
        guard let path else { return databases.insert(["```base"] + newDatabase.text.split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init) + ["```"]) }
        if let file = finder?.file(at: path) { insertDatabase(file) }
    }

    func insertDatabase(_ file: URL) {
        guard let note, let finder, let path = finder.relativePath(file) else { return NSSound.beep() }
        // Its name is enough, unless that finds another.
        let isEnough = finder.resolve(file.lastPathComponent, from: note)?.path == file.path
        databases.insert([Embed.markdown(for: isEnough ? file.lastPathComponent : path)])
    }
}
