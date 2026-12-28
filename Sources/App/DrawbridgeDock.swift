import AppKit

/// Where the Drawbridge is: a tray that comes down from the top, or a sidebar.
enum DrawbridgePosition: String, CaseIterable {
    case top, left, right
    var title: String { ["Top Tray", "Left Sidebar", "Right Sidebar"][tag] }
    /// Stands for it in menus.
    var tag: Int { Self.allCases.firstIndex(of: self)! }
}

/// The Drawbridge as a sidebar. Folded, it is a strip with a button for each slab.
final class DrawbridgeDock: NSView {
    static let widths: ClosedRange<CGFloat> = 200...560
    private static let strip: CGFloat = 34

    var onChoose: (Slab) -> Void = { _ in }
    var onUnfold: () -> Void = {}
    var isRight = false { didSet { needsLayout = true } }
    private(set) var isFolded = false
    private var width: CGFloat
    private var widthConstraint: NSLayoutConstraint!
    private weak var content: NSView?
    private let rail = NSStackView()
    private let edge = DockEdge()

    init() {
        let saved = Session.defaults.double(forKey: "drawbridgeWidth")
        width = saved == 0 ? 260 : min(max(saved, Self.widths.lowerBound), Self.widths.upperBound)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        widthConstraint = widthAnchor.constraint(equalToConstant: width)
        widthConstraint.isActive = true
        rail.orientation = .vertical
        rail.spacing = 12
        rail.edgeInsets = NSEdgeInsets(top: 10, left: 0, bottom: 0, right: 0)
        rail.addArrangedSubview(button("sidebar.left", "Unfold the Drawbridge", -1))
        for (n, slab) in Slab.allCases.enumerated() { rail.addArrangedSubview(button(slab.icon, slab.title, n)) }
        addSubview(rail)
        addSubview(edge)
        edge.onDrag = { [weak self] x in self?.drag(to: x) }
        edge.onDrop = { [weak self] in Session.defaults.set(self?.width ?? 0, forKey: "drawbridgeWidth") }
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        themeChanged()
    }

    required init?(coder: NSCoder) { nil }

    private func button(_ symbol: String, _ tip: String, _ tag: Int) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: tip) ?? NSImage(), target: self, action: #selector(chosen))
        button.symbolConfiguration = .init(pointSize: 14, weight: .regular)
        button.isBordered = false
        button.refusesFirstResponder = true
        button.toolTip = tip
        button.tag = tag
        return button
    }

    @objc private func chosen(_ sender: NSButton) {
        if sender.tag < 0 { onUnfold() } else { onChoose(Slab.allCases[sender.tag]) }
    }

    func hold(_ view: NSView) {
        content = view
        view.removeFromSuperview()
        view.translatesAutoresizingMaskIntoConstraints = true
        view.autoresizingMask = []
        addSubview(view, positioned: .below, relativeTo: edge)
        fold(isFolded)
    }

    func fold(_ folded: Bool) {
        isFolded = folded
        content?.isHidden = folded
        rail.isHidden = !folded
        edge.isHidden = folded
        widthConstraint.constant = folded ? Self.strip : width
        needsLayout = true
        needsDisplay = true
    }

    private func drag(to x: CGFloat) {
        let place = convert(NSPoint(x: x, y: 0), from: nil).x
        width = min(max((isRight ? bounds.width - place : place).rounded(), Self.widths.lowerBound), Self.widths.upperBound)
        widthConstraint.constant = width
    }

    override func layout() {
        super.layout()
        // A line's width is left at the inner edge.
        content?.frame = NSRect(x: isRight ? 1 : 0, y: 0, width: bounds.width - 1, height: bounds.height)
        rail.frame = bounds
        edge.frame = NSRect(x: isRight ? 0 : bounds.width - 6, y: 0, width: 6, height: bounds.height)
    }

    @objc private func themeChanged() {
        for case let button as NSButton in rail.arrangedSubviews { button.contentTintColor = Theme.drawbridge.color(.secondary) }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.drawbridge
        theme.color(isFolded ? .chrome : .sidebar).setFill()
        bounds.fill()
        theme.color(.line).setFill()
        NSRect(x: isRight ? 0 : bounds.width - 1, y: 0, width: 1, height: bounds.height).fill()
    }
}

/// The edge of the sidebar, which is dragged to change its width.
private final class DockEdge: NSView, PointerView {
    var onDrag: (CGFloat) -> Void = { _ in }
    var onDrop: () -> Void = {}
    override var mouseDownCanMoveWindow: Bool { false }
    func pointer(at point: NSPoint, command: Bool) -> NSCursor? { .resizeLeftRight }
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) { onDrag(event.locationInWindow.x) }
    override func mouseUp(with event: NSEvent) { onDrop() }
}
