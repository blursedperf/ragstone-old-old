import AVKit
import PDFKit

/// Implementing these replaces PDFKit's own behaviour, which opens a browser or another file.
/// This cannot be the view itself: PDFView forwards such calls to its delegate, without end.
private final class InertPDFDelegate: NSObject, PDFViewDelegate {
    func pdfViewWillClick(onLink sender: PDFView, with url: URL) {}
    func pdfViewOpenPDF(_ sender: PDFView, forRemoteGoToAction action: PDFActionRemoteGoTo) {}
    func pdfViewPerformPrint(_ sender: PDFView) {}
}

/// A PDF view that opens no links, runs no document actions, and copies text to this Mac only.
class SafePDFView: PDFView {
    private let inert = InertPDFDelegate()

    override init(frame: NSRect) {
        super.init(frame: frame)
        delegate = inert
        autoScales = true
        displayMode = .singlePageContinuous
        unregisterDraggedTypes()
    }

    required init?(coder: NSCoder) { nil }

    func show(_ document: PDFDocument, page: Int?) {
        self.document = document
        if let page, page > 0, let target = document.page(at: page - 1) { go(to: target) }
    }

    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                                 returnType: NSPasteboard.PasteboardType?) -> Any? { nil }
    override func quickLook(with event: NSEvent) {}

    override func copy(_ sender: Any?) {
        if let text = currentSelection?.string, !text.isEmpty { NSPasteboard.general.setPrivately(text) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.allowsContextMenuPlugIns = false
        menu.addItem(withTitle: "Copy", action: #selector(copy(_:)), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Zoom In", action: #selector(zoomIn(_:)), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Zoom Out", action: #selector(zoomOut(_:)), keyEquivalent: "").target = self
        return menu
    }

    override func mouseDown(with event: NSEvent) {
        // Form fields are view-only, because what is typed in them would not be saved.
        if annotation(at: event)?.type == "Widget" { return }
        super.mouseDown(with: event)
    }

    func location(_ event: NSEvent) -> (page: PDFPage, point: NSPoint)? {
        let p = convert(event.locationInWindow, from: nil)
        guard let page = page(for: p, nearest: false) else { return nil }
        return (page, convert(p, to: page))
    }

    func annotation(at event: NSEvent) -> PDFAnnotation? {
        location(event).flatMap { $0.page.annotation(at: $0.point) }
    }
}

enum Media {
    static func pdf(_ url: URL) throws -> PDFDocument {
        guard let document = PDFDocument(data: try NoteIO.readData(url, limit: NoteIO.maxPDFBytes)) else { throw NoteError.notPDF }
        return document
    }

    static func player(_ url: URL) -> AVPlayer {
        // A media file can point at other files or web addresses for its content. Never follow those.
        let asset = AVURLAsset(url: url, options: [
            AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue,
        ])
        let player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        player.allowsExternalPlayback = false // AirPlay
        player.preventsDisplaySleepDuringVideoPlayback = true
        return player
    }

    static func playerView(_ url: URL) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.showsSharingServiceButton = false
        view.allowsPictureInPicturePlayback = false
        view.showsFullScreenToggleButton = FileKind(url) == .video
        view.updatesNowPlayingInfoCenter = false
        view.allowsVideoFrameAnalysis = false
        view.player = player(url)
        view.setAccessibilityLabel(url.lastPathComponent)
        return view
    }
}

/// Fills the window with one audio or video file.
final class MediaPaneController: NSViewController {
    private(set) var playerView: AVPlayerView?

    override func loadView() { view = NSView() }

    func open(_ url: URL) throws {
        // Checks that it is an ordinary file, without reading it all.
        guard let handle = try? FileHandle(forReadingFrom: url), (try? handle.close()) != nil else { throw NoteError.missing }
        close()
        let player = Media.playerView(url)
        player.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(player)
        let guide = view.safeAreaLayoutGuide
        if FileKind(url) == .audio {
            NSLayoutConstraint.activate([
                player.centerYAnchor.constraint(equalTo: guide.centerYAnchor),
                player.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 40),
                player.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -40),
                player.heightAnchor.constraint(equalToConstant: EmbedCoordinator.audioHeight),
            ])
        } else {
            NSLayoutConstraint.activate([
                player.topAnchor.constraint(equalTo: guide.topAnchor),
                player.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
                player.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
                player.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            ])
        }
        playerView = player
    }

    func close() {
        playerView?.player?.pause()
        playerView?.player = nil
        playerView?.removeFromSuperview()
        playerView = nil
    }
}
