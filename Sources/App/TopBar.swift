import AppKit

/// The top of the window: the system's window buttons, the open Coffer, and the Drawbridge's button in the middle.
final class TopBar: NSView {
    static let height: CGFloat = 28
    let button = DrawbridgeButton(), coffer = CofferButton()

    init() {
        super.init(frame: .zero)
        button.translatesAutoresizingMaskIntoConstraints = false
        coffer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(button)
        addSubview(coffer)
        NSLayoutConstraint.activate([
            button.centerXAnchor.constraint(equalTo: centerXAnchor),
            button.centerYAnchor.constraint(equalTo: centerYAnchor),
            button.heightAnchor.constraint(equalToConstant: 20),
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 160),
            // Clear of the window's own buttons.
            coffer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 78),
            coffer.trailingAnchor.constraint(lessThanOrEqualTo: button.leadingAnchor, constant: -8),
            coffer.widthAnchor.constraint(lessThanOrEqualToConstant: 240),
            coffer.centerYAnchor.constraint(equalTo: centerYAnchor),
            coffer.heightAnchor.constraint(equalToConstant: 20),
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
    }

    required init?(coder: NSCoder) { nil }

    @objc private func themeChanged() {
        needsDisplay = true
        button.needsDisplay = true
        coffer.needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        theme.color(.topBar).setFill()
        bounds.fill()
        theme.color(.line).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }

    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseUp(with event: NSEvent) {
        if event.clickCount == 2 { window?.performZoom(nil) } else { super.mouseUp(with: event) }
    }
}

/// Says "Drawbridge", with an arrow and its shortcut.
final class DrawbridgeButton: NSButton {
    /// The name of the arrow, which shows where the Drawbridge is and whether it is open.
    var symbol = "chevron.down" { didSet { needsDisplay = true } }
    var isTaking = false
    var keys = "" { didSet { invalidateIntrinsicContentSize(); needsDisplay = true } }

    init() {
        super.init(frame: .zero)
        title = "Drawbridge"
        isBordered = false
        refusesFirstResponder = true
        setAccessibilityLabel("Drawbridge")
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }

    private func text(_ string: String, _ color: ThemeColor) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: Theme.current.color(color)])
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 12 + 12 + 8 + text(title, .buttonText).size().width + (keys.isEmpty ? 0 : 8 + text(keys, .buttonKey).size().width + 10) + 12, height: 20)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        (isHighlighted ? theme.blend(.buttonText, 0.14, into: .button) : theme.color(.button)).setFill()
        shape.fill()
        theme.color(.buttonLine).setStroke()
        shape.stroke()
        if window?.firstResponder === self { TabShape(theme: theme).ring(bounds) }

        let name = text(title, .buttonText), key = text(keys, .buttonKey)
        var x = ((bounds.width - (intrinsicContentSize.width - 24)) / 2).rounded()
        let configuration = NSImage.SymbolConfiguration(pointSize: 9, weight: .semibold).applying(.init(hierarchicalColor: theme.color(.buttonText)))
        if let arrow = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) {
            arrow.draw(in: NSRect(x: x + (12 - arrow.size.width) / 2, y: (bounds.height - arrow.size.height) / 2, width: arrow.size.width, height: arrow.size.height))
        }
        x += 20
        name.draw(at: NSPoint(x: x, y: (bounds.height - name.size().height) / 2))
        guard !keys.isEmpty else { return }
        x += name.size().width + 8
        let cap = NSRect(x: x + 0.5, y: 3.5, width: (key.size().width + 9).rounded(), height: bounds.height - 7)
        theme.color(.buttonKey).withAlphaComponent(0.6).setStroke()
        NSBezierPath(roundedRect: cap, xRadius: 3, yRadius: 3).stroke()
        key.draw(at: NSPoint(x: cap.minX + 4.5, y: (bounds.height - key.size().height) / 2))
    }
}
