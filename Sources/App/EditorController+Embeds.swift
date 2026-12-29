import AppKit

/// Files put in a note.
extension EditorController {
    /// Adds links to files on lines of their own, copying them into the folder if need be.
    func embed(_ files: [URL], at location: Int) {
        guard let note, let finder else { return }
        AttachmentImporter.bringIn(files, finder) { [weak self] paths, problem in
            guard let self else { return }
            if self.note == note, !paths.isEmpty { self.insert(paths.map(Embed.markdown(for:)), at: location) }
            if let problem { Dialog.tell(problem.localizedDescription, over: self.view.window) }
        }
    }

    private func insert(_ blocks: [String], at location: Int) {
        let text = textView.string as NSString
        let at = min(databases.outside(tables.outside(location)), text.length)
        let line = text.lineRange(for: NSRange(location: at, length: 0))
        let before = text.substring(with: NSRange(location: line.location, length: at - line.location))
        let after = text.substring(with: NSRange(location: at, length: NSMaxRange(line) - at))
        let blank = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let new = (blank(before) ? "" : "\n") + blocks.joined(separator: "\n") + (after.hasPrefix("\n") ? "" : "\n")
        textView.replace(NSRange(location: at, length: 0), with: new)
        textView.setSelectedRange(NSRange(location: min(at + new.utf16.count + (after.hasPrefix("\n") ? 1 : 0), textView.string.utf16.count), length: 0))
        // Files just copied in were not there when their lines were last measured.
        renderer.diskChanged()
    }
}
