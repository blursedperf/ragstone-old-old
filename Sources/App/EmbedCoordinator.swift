import AVKit
import PDFKit

/// Places PDFs and players under the lines of a note that embed them. The text only
/// leaves room for them, so the note itself stays plain Markdown.
final class EmbedCoordinator {
    static let audioHeight: CGFloat = 48
    private static let pdfHeight: CGFloat = 480
    private static let videoHeight: CGFloat = 380
    private static let missingHeight: CGFloat = 30

    private struct Item { var line: Int; var embed: Embed; var key: String }
    private struct Shown { var view: NSView; var url: URL?; var print: Fingerprint? }

    private unowned let textView: EditorTextView
    private var finder: FileFinder?
    private var note: URL?
    private var lines: [Line] = []
    private var items: [Item] = []
    private var shown: [String: Shown] = [:]
    private var resolved: [String: URL?] = [:]
    private var isScheduled = false

    var onOpen: (URL) -> Void = { _ in }
    var views: [NSView] { shown.values.map(\.view) }

    init(_ textView: EditorTextView) { self.textView = textView }

    func reset(note: URL?, finder: FileFinder?) {
        for key in shown.keys { remove(key) }
        self.note = note
        self.finder = finder
        resolved = [:]
        items = []
        lines = []
        reserve(0)
    }

    private func url(_ embed: Embed) -> URL? {
        if let known = resolved[embed.target] { return known }
        let url = note.flatMap { finder?.resolve(embed.target, from: $0) }
        resolved[embed.target] = .some(url)
        return url
    }

    func height(_ embed: Embed) -> CGFloat {
        guard url(embed) != nil else { return Self.missingHeight }
        switch embed.kind {
        case .pdf: return Self.pdfHeight
        case .video: return Self.videoHeight
        case .audio: return Self.audioHeight
        case .note, .database: return 0
        }
    }

    func update(_ lines: [Line], _ units: [UInt16]) {
        self.lines = lines
        var seen: [String: Int] = [:]
        items = lines.indices.compactMap { i in
            guard let embed = Styler.embed(lines[i], units) else { return nil }
            // The same file twice in a note needs two views. Numbering them keeps each view,
            // and anything playing in it, while text elsewhere is edited.
            let n = seen[embed.target, default: 0]
            seen[embed.target] = n + 1
            return Item(line: i, embed: embed, key: "\(n)/\(embed.page ?? 0)/\(embed.target)")
        }
        schedule()
    }

    /// Checks the files again. Returns the lines whose height is now different.
    func diskChanged() -> [Int] {
        guard !items.isEmpty else { return [] }
        let old = items.map { height($0.embed) }
        resolved = [:]
        let changed = zip(items, old).filter { height($0.embed) != $1 }.map(\.0.line)
        for item in items {
            guard let s = shown[item.key] else { continue }
            let now = url(item.embed)
            if s.url != now || (item.embed.kind == .pdf && now.flatMap(Fingerprint.init) != s.print) { remove(item.key) }
        }
        schedule()
        return changed
    }

    /// Lays out once the current change to the text has settled.
    func schedule() {
        guard !isScheduled, !(items.isEmpty && shown.isEmpty) else { return }
        isScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.isScheduled = false
            self?.layout()
        }
    }

    private func layout() {
        // A tab in the background keeps its views as they are, so audio there plays on.
        guard !textView.isHiddenOrHasHiddenAncestor,
              let manager = textView.layoutManager, let container = textView.textContainer, let storage = textView.textStorage else { return }
        let origin = textView.textContainerOrigin
        // Only files near the visible part of the note are opened.
        let near = textView.visibleRect.insetBy(dx: 0, dy: -500).offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = manager.glyphRange(forBoundingRect: near, in: container)
        let characters = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var live: Set<String> = []

        for item in items {
            let line = lines[item.line]
            guard NSMaxRange(line.range) <= storage.length else { return } // Out of date. An update follows.
            let isNear = NSIntersectionRange(line.range, characters).length > 0
            guard isNear || shown[item.key].map({ isInUse($0.view) }) == true else { continue }
            live.insert(item.key)
            if shown[item.key] == nil { add(item) }
            guard let view = shown[item.key]?.view else { continue }
            let last = manager.glyphIndexForCharacter(at: line.start + line.shape.contentLength - 1)
            let used = manager.lineFragmentUsedRect(forGlyphAt: last, effectiveRange: nil)
            let pad = container.lineFragmentPadding
            view.frame = NSRect(x: origin.x + pad, y: origin.y + used.maxY + 4,
                                width: max(0, container.size.width - 2 * pad), height: height(item.embed))
        }
        // The text system leaves no room after the last line, so ask for it.
        if let last = items.last, last.line == lines.count - 1, height(last.embed) > 0 {
            if live.contains(last.key), let view = shown[last.key]?.view { reserve(view.frame.maxY + textView.textContainerInset.height) }
        } else {
            reserve(0)
        }
        for key in shown.keys where !live.contains(key) { remove(key) }
    }

    private func reserve(_ height: CGFloat) {
        guard textView.minSize.height != height else { return }
        textView.minSize.height = height
        textView.sizeToFit()
    }

    /// A player that has been started keeps its place when scrolled out of sight.
    private func isInUse(_ view: NSView) -> Bool {
        guard let player = (view as? AVPlayerView)?.player else { return false }
        return player.rate != 0 || player.currentTime().seconds > 0
    }

    private func add(_ item: Item) {
        let file = url(item.embed)
        let view: NSView
        if let file {
            switch item.embed.kind {
            case .pdf:
                do { view = PDFCard(document: try Media.pdf(file), page: item.embed.page) { [weak self] in self?.onOpen(file) } }
                catch { view = Self.message(error.localizedDescription) }
            case .audio, .video: view = Media.playerView(file)
            case .note, .database: return
            }
        } else {
            view = Self.message("“\(item.embed.target)” is not in this folder.")
        }
        shown[item.key] = Shown(view: view, url: file, print: file.flatMap(Fingerprint.init))
        textView.addSubview(view)
    }

    private func remove(_ key: String) {
        guard let s = shown.removeValue(forKey: key) else { return }
        if let player = s.view as? AVPlayerView {
            player.player?.pause()
            player.player = nil
        }
        s.view.removeFromSuperview()
    }

    private static func message(_ text: String) -> NSView {
        let label = NSTextField(labelWithString: text)
        label.textColor = Theme.current.color(.secondary)
        label.lineBreakMode = .byTruncatingMiddle
        return label
    }
}

/// An embedded PDF: a scrolling view, with a button that opens it full size for markup.
private final class PDFCard: NSView {
    private let open: () -> Void
    private let name = NSTextField(labelWithString: "")

    init(document: PDFDocument, page: Int?, open: @escaping () -> Void) {
        self.open = open
        super.init(frame: .zero)
        name.stringValue = "\(document.pageCount) page\(document.pageCount == 1 ? "" : "s")"
        name.font = PlannerLook.font()
        name.lineBreakMode = .byTruncatingMiddle
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let button = PlannerButton("open", "Open and Mark Up") { [weak self] in self?.open() }
        let pdf = SafePDFView(frame: .zero)
        for v in [name, button, pdf] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            name.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            name.trailingAnchor.constraint(lessThanOrEqualTo: button.leadingAnchor, constant: -10),
            button.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            button.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            pdf.topAnchor.constraint(equalTo: button.bottomAnchor, constant: 6),
            pdf.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 1),
            pdf.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1),
            pdf.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
        ])
        pdf.show(document, page: page)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        themeChanged()
    }

    @objc private func themeChanged() {
        name.textColor = Theme.current.color(.secondary)
        for view in subviews + [self] { view.needsDisplay = true }
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        theme.color(.chrome).setFill()
        shape.fill()
        theme.color(.line).setStroke()
        shape.stroke()
    }
}
