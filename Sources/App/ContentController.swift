import AppKit

/// The right side of the window: a note, a PDF or a player, one at a time.
final class ContentController: NSViewController {
    let editor = EditorController()
    let pdf = PDFPaneController()
    let media = MediaPaneController()
    private var mediaURL: URL?

    /// The file that is open, of any kind.
    var file: URL? { editor.note ?? pdf.url ?? mediaURL }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 760, height: 640))
        for child in [editor, pdf, media] as [NSViewController] {
            addChild(child)
            child.view.frame = view.bounds
            child.view.autoresizingMask = [.width, .height]
            view.addSubview(child.view)
        }
        show(editor)
    }

    private func show(_ visible: NSViewController) {
        for child in children { child.view.isHidden = child !== visible }
    }

    /// The current file must have been saved first. If this throws, it stays open.
    func open(_ url: URL) throws {
        switch FileKind(url) {
        case .pdf:
            try pdf.open(url)
            closeMedia()
            editor.close(hasFolder: true)
            show(pdf)
        case .audio, .video:
            try media.open(url)
            mediaURL = url
            pdf.close()
            editor.close(hasFolder: true)
            show(media)
        case .note, nil:
            try editor.open(url)
            closeMedia()
            pdf.close()
            show(editor)
        }
    }

    func close() {
        closeMedia()
        pdf.close()
        editor.close(hasFolder: true)
        show(editor)
    }

    private func closeMedia() {
        media.close()
        mediaURL = nil
    }

    func save() -> Bool { editor.save() && pdf.save() }

    func moved(to url: URL) {
        if editor.note != nil { editor.noteMoved(to: url) } else if pdf.url != nil { pdf.moved(to: url) } else { mediaURL = url }
    }

    func diskChanged() {
        editor.diskChanged()
        if !pdf.diskChanged() { close() }
        if let mediaURL, Fingerprint(mediaURL) == nil { close() }
    }

    func focus() {
        let target: NSView? = editor.note != nil ? editor.textView : pdf.url != nil ? pdf.pdfView : media.playerView
        if let target { view.window?.makeFirstResponder(target) }
    }
}
