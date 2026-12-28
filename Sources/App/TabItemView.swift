import AppKit

/// One tab: an icon, a name and a close button.
final class TabItemView: NSView {
    var onSelect: () -> Void = {}
    var onClose: () -> Void = {}
    var onCloseOthers: () -> Void = {}
    /// The left edge the tab should have while it is being dragged, and where the pointer is in the window.
    var onDrag: (CGFloat, NSPoint) -> Void = { _, _ in }
    /// The drag ended. Gives the position the tab started from.
    var onDrop: (Int) -> Void = { _ in }
    var onSplit: (PaneTree.Side) -> Void = { _ in }
    /// Its pane is the one in use, which is shown when there are others.
    var isInUse = true { didSet { if isInUse != oldValue { themeChanged() } } }
    var index: () -> Int = { 0 }
    /// The pointer came or went, which changes how the row is drawn.
    var onHover: () -> Void = {}

    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let closeButton = NSButton()
    private var isSelected = false
    private(set) var isHovering = false
    /// Where a press began: the pointer, the tab's left edge, and its position.
    private var press: (x: CGFloat, y: CGFloat, left: CGFloat, index: Int)?
    private var isDragging = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        icon.symbolConfiguration = .init(pointSize: 11, weight: .regular)
        icon.contentTintColor = .secondaryLabelColor
        title.font = .systemFont(ofSize: 12)
        title.lineBreakMode = .byTruncatingMiddle
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close tab")
        closeButton.symbolConfiguration = .init(pointSize: 9, weight: .semibold)
        closeButton.isBordered = false
        closeButton.toolTip = "Close tab (⌘W)"
        closeButton.target = self
        closeButton.action = #selector(closeTab)
        for v in [icon, title, closeButton] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
            v.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            icon.widthAnchor.constraint(equalToConstant: 16),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 5),
            title.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -4),
            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            closeButton.widthAnchor.constraint(equalToConstant: 18),
            closeButton.heightAnchor.constraint(equalToConstant: 18),
        ])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.radioButton)
        setAccessibilitySubrole(.tabButtonSubrole)
    }

    required init?(coder: NSCoder) { nil }

    func show(_ label: TabLabel, isSelected: Bool) {
        title.stringValue = label.title
        icon.image = NSImage(systemSymbolName: label.symbol, accessibilityDescription: nil)
        toolTip = label.tip
        self.isSelected = isSelected
        themeChanged()
        setAccessibilityLabel(label.title)
        setAccessibilityValue(isSelected)
        refresh()
    }

    func themeChanged() {
        title.textColor = Theme.current.color(isSelected && isInUse ? .text : .secondary)
        icon.contentTintColor = Theme.current.color(isSelected && isInUse ? .accent : .secondary)
        closeButton.contentTintColor = Theme.current.color(.secondary)
    }

    private func refresh() {
        // Always there, but fainter until the tab is chosen or pointed at.
        closeButton.alphaValue = isSelected || isHovering ? 1 : 0.55
        onHover()
    }

    // MARK: Mouse

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Clicks on the icon and name count as clicks on the tab.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit.isDescendant(of: closeButton) ? hit : self
    }

    override func mouseEntered(with event: NSEvent) { isHovering = true; refresh() }
    override func mouseExited(with event: NSEvent) { isHovering = false; refresh() }

    override func mouseDown(with event: NSEvent) {
        onSelect()
        press = (event.locationInWindow.x, event.locationInWindow.y, frame.minX, index())
    }

    override func mouseDragged(with event: NSEvent) {
        guard let press else { return }
        let distance = event.locationInWindow.x - press.x
        if !isDragging, abs(distance) < 5, abs(event.locationInWindow.y - press.y) < 5 { return }
        if !isDragging { superview?.addSubview(self) } // Brings it in front of the others.
        isDragging = true
        onDrag(press.left + distance, event.locationInWindow)
    }

    override func mouseUp(with event: NSEvent) {
        if isDragging, let press { onDrop(press.index) }
        isDragging = false
        press = nil
    }

    /// The middle button closes a tab.
    override func otherMouseUp(with event: NSEvent) {
        if event.buttonNumber == 2 { onClose() } else { super.otherMouseUp(with: event) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.allowsContextMenuPlugIns = false
        menu.addItem(withTitle: "Close Tab", action: #selector(closeTab), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Close Other Tabs", action: #selector(closeOthers), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Split Right", action: #selector(splitRight), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Split Down", action: #selector(splitDown), keyEquivalent: "").target = self
        return menu
    }

    @objc private func closeTab() { onClose() }
    @objc private func closeOthers() { onCloseOthers() }
    @objc private func splitRight() { onSplit(.right) }
    @objc private func splitDown() { onSplit(.down) }

    override func accessibilityPerformPress() -> Bool {
        onSelect()
        return true
    }
}
