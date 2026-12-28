import PDFKit

/// The row of controls above a PDF: markup tools on the left, pages and zoom on the right.
final class PDFMarkupBar: NSStackView {
    private static let colors: [(name: String, color: NSColor)] = [
        ("Yellow", .systemYellow), ("Green", .systemGreen), ("Blue", .systemBlue), ("Red", .systemRed), ("Black", .black),
    ]

    var onTool: (MarkupTool) -> Void = { _ in }
    var onColor: (NSColor) -> Void = { _ in }

    var tool: MarkupTool {
        get { MarkupTool(rawValue: tools.selectedSegment) ?? .select }
        set { tools.selectedSegment = newValue.rawValue }
    }
    var page: String {
        get { pageLabel.stringValue }
        set { pageLabel.stringValue = newValue }
    }

    private let tools = NSSegmentedControl()
    private let colorButton = NSPopUpButton()
    private let notice = NSTextField(labelWithString: "")
    private let pageLabel = NSTextField(labelWithString: "")

    init(_ pdfView: PDFView) {
        super.init(frame: .zero)
        setUpTools()
        setUpColors()
        notice.textColor = .secondaryLabelColor
        notice.lineBreakMode = .byTruncatingTail
        notice.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pageLabel.textColor = .secondaryLabelColor
        pageLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)

        setViews([tools, colorButton, notice], in: .leading)
        setViews([
            pageLabel,
            button("chevron.up", "Previous page", #selector(PDFView.goToPreviousPage(_:)), pdfView),
            button("chevron.down", "Next page", #selector(PDFView.goToNextPage(_:)), pdfView),
            button("minus.magnifyingglass", "Zoom out", #selector(PDFView.zoomOut(_:)), pdfView),
            button("plus.magnifyingglass", "Zoom in", #selector(PDFView.zoomIn(_:)), pdfView),
        ], in: .trailing)
        edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
    }

    required init?(coder: NSCoder) { nil }

    func allowMarkup(_ ok: Bool) {
        tools.isEnabled = ok
        colorButton.isEnabled = ok
        notice.stringValue = ok ? "" : "Protected PDF: view only"
    }

    private func setUpTools() {
        tools.segmentCount = MarkupTool.allCases.count
        tools.trackingMode = .selectOne
        for tool in MarkupTool.allCases {
            tools.setImage(NSImage(systemSymbolName: tool.label.symbol, accessibilityDescription: tool.label.name), forSegment: tool.rawValue)
            tools.setToolTip(tool.label.name, forSegment: tool.rawValue)
        }
        tools.target = self
        tools.action = #selector(toolChanged)
    }

    private func setUpColors() {
        for (name, color) in Self.colors {
            colorButton.addItem(withTitle: name)
            colorButton.lastItem?.image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
                color.setFill()
                NSBezierPath(ovalIn: rect).fill()
                return true
            }
        }
        colorButton.setAccessibilityLabel("Markup colour")
        colorButton.target = self
        colorButton.action = #selector(colorChanged)
    }

    private func button(_ symbol: String, _ name: String, _ action: Selector, _ target: AnyObject) -> NSButton {
        let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: name)!, target: target, action: action)
        b.toolTip = name
        return b
    }

    @objc private func toolChanged() { onTool(tool) }
    @objc private func colorChanged() { onColor(Self.colors[max(0, colorButton.indexOfSelectedItem)].color) }
}
