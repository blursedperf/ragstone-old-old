import Foundation

/// After a rename, rewrites the links in every note so that they still lead to the same files.
final class LinkUpdater {
    /// One rename at a time, so that each sees the folder as the last one left it.
    private let queue = DispatchQueue(label: "links", qos: .userInitiated)

    struct Result {
        var links = 0
        /// Notes that hold a link that could not be updated.
        var failed: [String] = []
    }

    /// Changes notes on disk, except those that `isOpen` says a tab is showing. The rewriter is
    /// handed back for those, so that the change is made in the tab and can be undone there.
    func update(root: URL, from old: URL, to new: URL, open: Set<URL>, then done: @escaping (LinkRewriter, Result) -> Void) {
        let path = { (url: URL) in String(url.path.dropFirst(root.path.count + 1)) }
        let move = Move(old: path(old), new: path(new))
        queue.async {
            let paths = FileFinder.paths(in: root)
            let rewriter = LinkRewriter(move, paths: paths)
            var result = Result()
            for path in paths where FileKind(ext: (path as NSString).pathExtension) == .note {
                let url = root.appendingPathComponent(path, isDirectory: false)
                if !open.contains(url) { Self.rewrite(url, path, rewriter, &result) }
            }
            DispatchQueue.main.async { done(rewriter, result) }
        }
    }

    /// Waits for updates under way to finish writing.
    func wait() { queue.sync {} }

    private static func rewrite(_ url: URL, _ path: String, _ rewriter: LinkRewriter, _ result: inout Result) {
        guard let (text, data) = try? NoteIO.read(url), text.contains("[") else { return }
        let units = Array(text.utf16)
        let (edits, failed) = rewriter.edits(for: units, note: path)
        if failed > 0 { result.failed.append(path) }
        guard !edits.isEmpty else { return }
        do {
            // Leave the note alone if something else changed it just now.
            guard try NoteIO.readData(url) == data else { throw NoteError.exists }
            try NoteIO.write(Data(String(decoding: TextEdit.apply(edits, to: units), as: UTF16.self).utf8), to: url)
            result.links += edits.count
        } catch { result.failed.append(path) }
    }
}
