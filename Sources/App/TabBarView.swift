import AppKit

/// Lays the tabs out in a row, scrolling when they no longer fit, and handles dragging them.
final class TabBarView: NSView {
    static var height: CGFloat { Theme.current.tabs.height }
    private static let narrowest: CGFloat = 84
    private static let addWidth: CGFloat = 32

    var onSelect: (Int) -> Void = { _ in }
    var onClose: (Int) -> Void = { _ in }
    var onCloseOthers: (Int) -> Void = { _ in }
    var onMove: (Int, Int) -> Void = { _, _ in }
    var onNew: () -> Void = {}

    private(set) var items: [TabItemView] = []
    private var selected = 0
    private let scroll = NSScrollView()
    private let row = TabRowView()
    private let add = NSButton()

    override init(frame: NSRect) {
        super.init(frame: frame)
        scroll.documentView = row
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.verticalScrollElasticity = .none
        add.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "New tab")
        add.toolTip = "New tab (⌘T)"
        add.isBordered = false
        add.target = self
        add.action = #selector(addTab)
        addSubview(scroll)
        addSubview(add)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        setAccessibilityElement(true)
        setAccessibilityRole(.tabGroup)
        setAccessibilityLabel("Open files")
    }

    required init?(coder: NSCoder) { nil }

    @objc private func themeChanged() {
        needsDisplay = true
        needsLayout = true
        add.contentTintColor = Theme.current.color(.secondary)
        for item in items { item.themeChanged() }
    }

    @objc private func addTab() { onNew() }

    func show(_ labels: [TabLabel], selected: Int) {
        while items.count > labels.count { items.removeLast().removeFromSuperview() }
        while items.count < labels.count { items.append(makeItem()) }
        for (i, item) in items.enumerated() { item.show(labels[i], isSelected: i == selected) }
        self.selected = selected
        add.contentTintColor = Theme.current.color(.secondary)
        needsLayout = true
        layoutSubtreeIfNeeded()
        if items.indices.contains(selected) { row.scrollToVisible(items[selected].frame) }
    }

    /// Items are asked for by identity, because dragging changes their order.
    private func makeItem() -> TabItemView {
        let item = TabItemView()
        let index = { [weak self, weak item] in self?.items.firstIndex { $0 === item } }
        item.onSelect = { [weak self] in index().map { self?.onSelect($0) } }
        item.onClose = { [weak self] in index().map { self?.onClose($0) } }
        item.onCloseOthers = { [weak self] in index().map { self?.onCloseOthers($0) } }
        item.onDrag = { [weak self, weak item] x in item.map { self?.drag($0, toX: x) } }
        item.onDrop = { [weak self] from in index().map { self?.drop(from, $0) } }
        item.index = { index() ?? 0 }
        item.onHover = { [weak self] in self?.drawRow() }
        row.addSubview(item)
        return item
    }

    // MARK: Layout

    private var itemWidth: CGFloat {
        let room = (bounds.width - Self.addWidth - 2 * side) / CGFloat(max(items.count, 1))
        return min(max(room, Self.narrowest), Theme.current.tabs.width).rounded(.down)
    }

    private var side: CGFloat { TabShape(theme: .current).side }

    override func layout() {
        super.layout()
        let total = itemWidth * CGFloat(items.count) + 2 * side
        let shown = min(total, bounds.width - Self.addWidth)
        scroll.frame = NSRect(x: 0, y: 0, width: max(0, shown), height: bounds.height)
        row.frame = NSRect(x: 0, y: 0, width: total, height: bounds.height)
        add.frame = NSRect(x: max(0, shown), y: 0, width: Self.addWidth, height: bounds.height)
        arrange()
    }

    private func arrange(except dragged: TabItemView? = nil) {
        for (i, item) in items.enumerated() where item !== dragged {
            item.frame = NSRect(x: side + CGFloat(i) * itemWidth, y: 0, width: itemWidth, height: bounds.height - TabShape.top)
        }
        drawRow()
    }

    private func drawRow() {
        row.tabs = items.map(\.frame)
        row.chosen = selected
        row.hovered = items.firstIndex(where: \.isHovering)
        row.needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) { TabShape(theme: .current).drawBar(bounds) }

    // MARK: Dragging

    private func drag(_ item: TabItemView, toX x: CGFloat) {
        item.frame.origin.x = min(max(side, x), row.frame.width - side - itemWidth)
        let target = min(items.count - 1, max(0, Int((item.frame.midX - side) / itemWidth)))
        guard let from = items.firstIndex(where: { $0 === item }) else { return }
        if from != target {
            let chosen = items[selected]
            items.insert(items.remove(at: from), at: target)
            selected = items.firstIndex { $0 === chosen } ?? selected
            arrange(except: item)
        }
        drawRow()
    }

    /// The items are already in their new order, so put them back first: the move itself
    /// belongs to whoever owns the tabs, who then calls `show`.
    private func drop(_ from: Int, _ to: Int) {
        items.insert(items.remove(at: to), at: from)
        if from == to { arrange() } else { onMove(from, to) }
    }
}

/// Holds the tabs, and draws the shapes behind their names.
private final class TabRowView: NSView {
    var tabs: [NSRect] = []
    var chosen: Int?
    var hovered: Int?
    override func draw(_ dirtyRect: NSRect) { TabShape(theme: .current).draw(tabs, chosen: chosen, hovered: hovered) }
}
