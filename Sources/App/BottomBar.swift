import AppKit

/// The foot of the window: the settings cog, then the note's length, its citations and what is due.
final class BottomBar: NSView {
    static let height: CGFloat = 24
    let settings = BottomBar.button("gearshape", "Settings")
    let due = BottomBar.button("checklist", "Show tasks")
    let cites = BottomBar.button("checkmark", "List the problems with this note’s citations")
    let count = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        count.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        let row = NSStackView()
        row.setViews([settings], in: .leading)
        row.setViews([count, cites, due], in: .trailing)
        row.spacing = 14
        row.edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        cites.isHidden = true
        settings.setAccessibilityLabel("Settings")
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor), row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 1), row.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        themeChanged()
    }

    required init?(coder: NSCoder) { nil }

    private static func button(_ symbol: String, _ tip: String) -> NSButton {
        let button = NSButton(title: "", image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage(), target: nil, action: nil)
        button.symbolConfiguration = .init(pointSize: 11, weight: .regular)
        button.isBordered = false
        button.imagePosition = .imageLeading
        button.imageHugsTitle = true
        button.refusesFirstResponder = true
        button.tip = tip
        return button
    }

    func show(hasFolder: Bool, count text: String, due number: Int) {
        count.stringValue = text
        due.title = number == 0 ? "No tasks due" : DrawbridgeSearch.count(number, "task") + " due"
        due.isHidden = !hasFolder
        themeChanged()
    }

    @objc func themeChanged() {
        let theme = Theme.current, color = theme.color(.secondary)
        for button in [settings, cites, due] {
            button.contentTintColor = color
            button.attributedTitle = NSAttributedString(string: button.title, attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: color])
        }
        settings.imagePosition = .imageOnly
        count.textColor = color
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        Theme.current.color(.chrome).setFill()
        bounds.fill()
        Theme.current.color(.line).setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
}
