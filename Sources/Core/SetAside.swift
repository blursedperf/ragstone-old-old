import Foundation

/// Versions of a note that iCloud set aside, because it was changed on two devices before they could agree. iCloud
/// keeps one in place and hides the others, so they are brought out beside it.
enum SetAside {
    /// One version: its text, when it was written, and the device it came from.
    struct Version { var data: Data; var date: Date?; var device: String? }

    /// Makes a copy of each hidden version. Returns the copies, by the note they belong to. Can wait on iCloud, so call
    /// it away from the main thread.
    static func bringOut(_ paths: [String], in root: URL) -> [(note: String, copy: URL)] {
        guard FileManager.default.isUbiquitousItem(at: root) else { return [] }
        var copies: [(note: String, copy: URL)] = []
        for path in paths {
            let url = root.appendingPathComponent(path, isDirectory: false)
            guard (try? url.resourceValues(forKeys: [.ubiquitousItemHasUnresolvedConflictsKey]))?.ubiquitousItemHasUnresolvedConflicts == true,
                  let hidden = NSFileVersion.unresolvedConflictVersionsOfItem(at: url) else { continue }
            for version in hidden {
                // One that can't be read or copied yet stays hidden, and is tried again next time.
                guard let data = try? NoteIO.readData(version.url, limit: NoteIO.maxBytes) else { continue }
                do {
                    let copy = try keep(Version(data: data, date: version.modificationDate, device: version.localizedNameOfSavingComputer), beside: url)
                    version.isResolved = true
                    if let copy { copies.append((path, copy)) }
                } catch { continue }
            }
        }
        return copies
    }

    /// Nil if its text is already in the note or in a copy, as when another device got there first.
    static func keep(_ version: Version, beside note: URL) throws -> URL? {
        let base = note.deletingPathExtension().lastPathComponent + " (conflict \(Day.today(version.date ?? Date()).text)", folder = note.deletingLastPathComponent()
        let near = (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.filter { $0.hasPrefix(base) } ?? []
        guard !([note] + near.map { folder.appendingPathComponent($0) }).contains(where: { (try? NoteIO.readData($0, limit: NoteIO.maxBytes)) == version.data }) else { return nil }
        let device = version.device.flatMap { try? NoteIO.validName(String($0.prefix(40))) }.map { " from " + $0 } ?? ""
        let copy = NoteIO.freeURL(in: folder, base: base + device + ")", ext: note.pathExtension)
        try NoteIO.write(version.data, to: copy)
        return copy
    }
}

/// Looks for hidden versions whenever the folder changes, one look at a time.
final class SetAsideWatch {
    private let root: URL, queue = DispatchQueue(label: "ragstone.set-aside", qos: .utility)
    /// The notes to look at when the look under way is done.
    private var next: [String]?
    private var isLooking = false
    /// Given the copies that were made.
    var onFind: ([(note: String, copy: URL)]) -> Void = { _ in }

    init(root: URL) { self.root = root }

    func look(at paths: [String]) {
        guard !isLooking else { next = paths; return }
        isLooking = true
        queue.async { [weak self, root] in
            let found = SetAside.bringOut(paths, in: root)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLooking = false
                if !found.isEmpty { self.onFind(found) }
                if let paths = self.next { self.next = nil; self.look(at: paths) }
            }
        }
    }

    /// What to say about the copies.
    static func words(_ found: [(note: String, copy: URL)]) -> (title: String, text: String) {
        let names = found.prefix(5).map { "“\($0.copy.deletingPathExtension().lastPathComponent)”" }.joined(separator: "\n")
        let title = found.count == 1 ? "“\(((found[0].note as NSString).lastPathComponent as NSString).deletingPathExtension)” was changed on two devices" : "Some notes were changed on two devices"
        return (title, "iCloud chose one version. The other is kept beside it:\n" + names + (found.count > 5 ? "\nand \(found.count - 5) more" : ""))
    }
}
