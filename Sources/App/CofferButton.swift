import AppKit

/// The open Coffer's name, at the left of the top bar beside the window's buttons. A click lists the others.
final class CofferButton: NSButton {
    var name = "" { didSet { setAccessibilityLabel("Coffer: " + name); invalidateIntrinsicContentSize(); needsDisplay = true } }
    private var isUnderMouse = false { didSet { needsDisplay = true } }

    init() {
        super.init(frame: .zero)
        title = ""
        isBordered = false
        refusesFirstResponder = true
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tip = "Switch Coffer"
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }

    private var words: NSAttributedString {
        let line = NSMutableParagraphStyle()
        line.lineBreakMode = .byTruncatingTail
        return NSAttributedString(string: name, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: Theme.current.color(.buttonText), .paragraphStyle: line])
    }

    override var intrinsicContentSize: NSSize { NSSize(width: 26 + words.size().width.rounded(.up) + 22, height: 20) }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        if isUnderMouse || isHighlighted {
            theme.blend(.buttonText, isHighlighted ? 0.18 : 0.1, into: .topBar).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
        }
        let height = words.size().height
        icon("house", 11, in: NSRect(x: 6, y: 0, width: 16, height: bounds.height))
        words.draw(in: NSRect(x: 26, y: ((bounds.height - height) / 2).rounded(), width: max(0, bounds.width - 48), height: height))
        icon("chevron.up.chevron.down", 8, in: NSRect(x: bounds.width - 18, y: 0, width: 12, height: bounds.height))
    }

    private func icon(_ symbol: String, _ size: CGFloat, in box: NSRect) {
        let look = NSImage.SymbolConfiguration(pointSize: size, weight: .medium).applying(.init(hierarchicalColor: Theme.current.color(.buttonText)))
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(look) else { return }
        image.draw(in: NSRect(x: box.midX - image.size.width / 2, y: box.midY - image.size.height / 2, width: image.size.width, height: image.size.height))
    }

    // MARK: The mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isUnderMouse = true }
    override func mouseExited(with event: NSEvent) { isUnderMouse = false }
}
