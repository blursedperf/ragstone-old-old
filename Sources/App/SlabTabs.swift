import AppKit

/// The row of slabs under the search box.
final class SlabTabs: NSStackView {
    static let height: CGFloat = 32
    var onChoose: (Slab) -> Void = { _ in }
    /// Only the chosen tab says its name.
    var isNarrow = false { didSet { spacing = isNarrow ? 14 : 24 } }
    private var chosen: Slab?
    private let buttons = Slab.allCases.enumerated().map { n, slab in
        let button = NSButton(title: slab.title, image: NSImage(systemSymbolName: slab.icon, accessibilityDescription: nil) ?? NSImage(), target: nil, action: nil)
        button.tag = n
        button.isBordered = false
        button.imagePosition = .imageLeading
        button.imageHugsTitle = true
        button.refusesFirstResponder = true
        button.toolTip = "\(slab.title) (⌘\(n + 1))"
        button.setAccessibilityRole(.radioButton)
        return button
    }

    init() {
        super.init(frame: .zero)
        spacing = 24
        edgeInsets = NSEdgeInsets(top: TabShape.top, left: 20, bottom: 0, right: 20)
        for button in buttons {
            button.target = self
            button.action = #selector(clicked)
            addArrangedSubview(button)
        }
    }

    required init?(coder: NSCoder) { nil }

    /// As wide whether or not it is chosen, so that the others stay where they are.
    private static func name(_ title: String, _ isChosen: Bool, _ color: NSColor) -> NSAttributedString {
        func text(_ weight: NSFont.Weight) -> NSMutableAttributedString { NSMutableAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: weight), .foregroundColor: color]) }
        let bold = text(.semibold), plain = text(.regular)
        if isChosen { return bold }
        plain.addAttribute(.kern, value: (bold.size().width - plain.size().width) / CGFloat(max(title.count, 1)), range: NSRange(location: 0, length: plain.length))
        return plain
    }

    @objc private func clicked(_ sender: NSButton) { onChoose(Slab.allCases[sender.tag]) }

    /// `chosen` is nil while search results cover the slabs.
    func show(_ chosen: Slab?) {
        let theme = Theme.drawbridge
        self.chosen = chosen
        needsDisplay = true
        for (button, slab) in zip(buttons, Slab.allCases) {
            let isChosen = slab == chosen
            let color = theme.color(isChosen ? .accent : .secondary)
            button.attributedTitle = Self.name(slab.title, isChosen, color)
            button.contentTintColor = color
            button.imagePosition = isNarrow && !isChosen ? .imageOnly : .imageLeading
            button.setAccessibilityValue(isChosen)
        }
    }

    override func layout() {
        super.layout()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let shape = TabShape(theme: .drawbridge, page: .sidebar)
        shape.drawBar(bounds)
        let room = spacing / 2
        shape.draw(buttons.map { NSRect(x: $0.frame.minX - room, y: 0, width: $0.frame.width + 2 * room, height: bounds.height - TabShape.top) },
                   chosen: chosen.flatMap(Slab.allCases.firstIndex), hovered: nil)
    }
}
