import PDFKit

/// The row of controls above a PDF: markup tools on the left, pages and zoom on the right.
final class PDFMarkupBar: NSStackView {
    private static let colors: [(name: String, color: NSColor)] = [
        ("Yellow", .systemYellow), ("Green", .systemGreen), ("Blue", .systemBlue), ("Red", .systemRed), ("Black", .black),
    ]

    var onTool: (MarkupTool) -> Void = { _ in }
    var onColor: (NSColor) -> Void = { _ in }

    var tool: MarkupTool {
        get { MarkupTool.allCases.first { tools[$0.rawValue].isOn } ?? .select }
        set { for (n, button) in tools.enumerated() { button.isOn = n == newValue.rawValue } }
    }
    var page: String {
        get { pageLabel.stringValue }
        set { pageLabel.stringValue = newValue }
    }

    private var tools: [PlannerButton] = []
    private lazy var colorButton = DropDown("color", Self.colors.map(\.name), pictures: Self.colors.map { Self.dot($0.color) }, chosen: 0, label: "Markup colour") { [weak self] in self?.onColor(Self.colors[$0].color) }
    private let notice = NSTextField(labelWithString: "")
    private let pageLabel = NSTextField(labelWithString: "")

    init(_ pdfView: PDFView) {
        super.init(frame: .zero)
        tools = MarkupTool.allCases.map { tool in
            PlannerButton("tool:\(tool.rawValue)", "", symbol: tool.label.symbol, .bare, tip: tool.label.name) { [weak self] in
                self?.tool = tool
                self?.onTool(tool)
            }
        }
        tool = .select
        notice.font = PlannerLook.font(11)
        notice.lineBreakMode = .byTruncatingTail
        notice.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pageLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)

        setViews(tools + [colorButton, notice], in: .leading)
        spacing = 4
        setCustomSpacing(12, after: tools.last!)
        setCustomSpacing(12, after: colorButton)
        setViews([
            pageLabel,
            button("chevron.up", "Previous page", #selector(PDFView.goToPreviousPage(_:)), pdfView),
            button("chevron.down", "Next page", #selector(PDFView.goToNextPage(_:)), pdfView),
            button("minus.magnifyingglass", "Zoom out", #selector(PDFView.zoomOut(_:)), pdfView),
            button("plus.magnifyingglass", "Zoom in", #selector(PDFView.zoomIn(_:)), pdfView),
        ], in: .trailing)
        setCustomSpacing(10, after: pageLabel)
        edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        // In a narrow page, what matters least goes first instead of running off the edge.
        setClippingResistancePriority(.defaultLow, for: .horizontal)
        for (n, view) in ([notice] + views(in: .trailing).reversed() + [colorButton]).enumerated() { setVisibilityPriority(.init(Float(500 + n)), for: view) }
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        themeChanged()
    }

    required init?(coder: NSCoder) { nil }

    @objc private func themeChanged() {
        for label in [notice, pageLabel] { label.textColor = Theme.current.color(.secondary) }
        for view in arrangedSubviews + [self] { view.needsDisplay = true }
    }

    /// The page's colour, so that the open tab runs into it, with a line under it.
    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        theme.color(.background).setFill()
        bounds.fill()
        theme.color(.line).setFill()
        NSRect(x: 0, y: isFlipped ? bounds.height - 1 : 0, width: bounds.width, height: 1).fill()
    }

    func allowMarkup(_ ok: Bool) {
        for button in tools { button.isEnabled = ok }
        colorButton.isEnabled = ok
        notice.stringValue = ok ? "" : "Protected PDF: view only"
    }

    private static func dot(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
    }

    private func button(_ symbol: String, _ name: String, _ action: Selector, _ target: AnyObject) -> PlannerButton {
        PlannerButton(name, "", symbol: symbol, .bare, tip: name) { [weak target] in NSApp.sendAction(action, to: target, from: nil) }
    }
}
