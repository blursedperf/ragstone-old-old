import AppKit

/// The row of slabs under the search box.
final class SlabTabs: NSStackView {
    var onChoose: (Slab) -> Void = { _ in }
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
        spacing = 18
        edgeInsets = NSEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        for button in buttons {
            button.target = self
            button.action = #selector(clicked)
            addArrangedSubview(button)
        }
    }

    required init?(coder: NSCoder) { nil }

    @objc private func clicked(_ sender: NSButton) { onChoose(Slab.allCases[sender.tag]) }

    /// `chosen` is nil while search results cover the slabs.
    func show(_ chosen: Slab?) {
        let theme = Theme.current
        for (button, slab) in zip(buttons, Slab.allCases) {
            let isChosen = slab == chosen
            let color = theme.color(isChosen ? .accent : .secondary)
            button.attributedTitle = NSAttributedString(string: slab.title, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: isChosen ? .semibold : .regular), .foregroundColor: color])
            button.contentTintColor = color
            button.setAccessibilityValue(isChosen)
        }
    }
}
