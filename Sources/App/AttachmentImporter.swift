import AppKit
import UniformTypeIdentifiers

/// Chooses files to embed, and copies those from elsewhere into the Attachments folder.
enum AttachmentImporter {
    static func choose(in window: NSWindow, startingAt folder: URL?, then use: @escaping ([URL]) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.pdf, .audio, .movie]
        panel.directoryURL = folder
        panel.prompt = "Embed"
        panel.message = "Choose PDF, audio or video files. Files from outside this folder are copied into Attachments."
        panel.beginSheetModal(for: window) { response in
            guard response == .OK else { return }
            let files = panel.urls.filter { FileKind($0) != nil }
            if files.count < panel.urls.count {
                let alert = NSAlert()
                alert.messageText = "Some files can’t be embedded"
                alert.informativeText = "Ragstone plays MP3, M4A, AAC, WAV, AIFF, CAF, FLAC, MP4, M4V and MOV files, and shows PDFs."
                alert.runModal()
            }
            if !files.isEmpty { use(files) }
        }
    }

    /// Gives back each file's path from the notes folder. Copies off the main thread, as files can be large.
    static func bringIn(_ files: [URL], _ resolver: EmbedResolver, then done: @escaping ([String], Error?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var paths: [String] = []
            var problem: Error?
            for file in files {
                do { paths.append(try resolver.relativePath(file) ?? copy(file, resolver)) } catch { problem = error }
            }
            DispatchQueue.main.async { done(paths, problem) }
        }
    }

    private static func copy(_ file: URL, _ resolver: EmbedResolver) throws -> String {
        var info = stat()
        guard lstat(file.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { throw NoteError.notRegularFile }
        let folder = resolver.root.appendingPathComponent("Attachments", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = NoteIO.freeURL(in: folder, base: file.deletingPathExtension().lastPathComponent, ext: file.pathExtension)
        try FileManager.default.copyItem(at: file, to: copy)
        guard let path = resolver.relativePath(copy) else { throw NoteError.missing }
        return path
    }
}
