import AVKit
import PDFKit
import UIKit

/// One open file. A page is made the first time its tab is shown, and kept until the tab is closed.
class Page: UIViewController {
    private(set) var url: URL
    init(_ url: URL) { self.url = url; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { nil }

    func moved(to url: URL) { self.url = url }
    /// Something in the notes folder may have changed.
    func diskChanged() {}
    func themeChanged() { view.backgroundColor = Theme.current.color(.background) }
    func save() {}

    static func make(for url: URL) -> Page {
        switch FileKind(url) {
        case .pdf: DocumentPage(url)
        case .audio, .video: MediaPage(url)
        case .database: DatabasePage(url)
        default: NotePage(url)
        }
    }
}

/// Shows a PDF. Marking one up is only on the Mac for now.
final class DocumentPage: Page, PDFViewDelegate {
    private let pdf = PDFView()
    private var startPage: Int?

    override func viewDidLoad() {
        super.viewDidLoad()
        pdf.fill(view)
        pdf.delegate = self
        pdf.autoScales = true
        themeChanged()
        let url = url
        NoteFile.queue.async { [weak self] in
            var data: Data?, refused: NSError?
            NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &refused) { data = try? NoteIO.readData($0, limit: NoteIO.maxPDFBytes) }
            let document = data.flatMap(PDFDocument.init)
            DispatchQueue.main.async {
                guard let self else { return }
                guard let document else { return self.tell("“\(url.lastPathComponent)” could not be opened", NoteError.notPDF.localizedDescription) }
                self.pdf.document = document
                self.startPage.map(self.go)
            }
        }
    }

    /// Counted from 1.
    func go(to page: Int) {
        guard let document = pdf.document else { startPage = page; return }
        if let page = document.page(at: page - 1) { pdf.go(to: page) }
    }

    override func themeChanged() {
        super.themeChanged()
        pdf.backgroundColor = Theme.current.color(.background)
    }

    /// Links in a PDF would open a browser, so they do nothing.
    func pdfViewWillClick(onLink sender: PDFView, with url: URL) {}
}

/// Plays a recording or a film.
final class MediaPage: Page {
    private let player = AVPlayerViewController()

    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(player)
        player.view.fill(view)
        player.didMove(toParent: self)
        // A film can name other files and web streams to play. None of those are followed.
        let asset = AVURLAsset(url: url, options: [AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue])
        player.player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        player.player?.allowsExternalPlayback = false
        player.updatesNowPlayingInfoCenter = false
        player.allowsPictureInPicturePlayback = false
        themeChanged()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        player.player?.pause()
    }
}

final class DatabasePage: Page {
    override func viewDidLoad() {
        super.viewDidLoad()
        themeChanged()
    }

    override func themeChanged() {
        super.themeChanged()
        view.subviews.forEach { $0.removeFromSuperview() }
        let label = Look.label("Databases open only on the Mac for now.", Look.font(17), Theme.current.color(.secondary), lines: 0)
        label.textAlignment = .center
        view.add(label)
        NSLayoutConstraint.activate([label.centerYAnchor.constraint(equalTo: view.centerYAnchor), label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32), label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32)])
    }
}
