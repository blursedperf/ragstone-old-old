import AppKit

/// Lays the tabs out in a row, scrolling when they no longer fit, and handles dragging them.
final class TabBarView: NSView {
    static let height: CGFloat = 36
    private static let widths: ClosedRange<CGFloat> = 110...220
    private static let addWidth: CGFloat = 36

    var onSelect: (Int) -> Void = { _ in }
    var onClose: (Int) -> Void = { _ in }
    var onCloseOthers: (Int) -> Void = { _ in }
    var onMove: (Int, Int) -> Void = { _, _ in }
    var onNew: () -> Void = {}

    private(set) var items: [TabItemView] = []
    private var selected = 0
    private let scroll = NSScrollView()
    private let row = NSView()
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
        for item in items { item.themeChanged() }
    }

    @objc private func addTab() { onNew() }

    func show(_ labels: [TabLabel], selected: Int) {
        while items.count > labels.count { items.removeLast().removeFromSuperview() }
        while items.count < labels.count { items.append(makeItem()) }
        for (i, item) in items.enumerated() { item.show(labels[i], isSelected: i == selected) }
        self.selected = selected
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
        row.addSubview(item)
        return item
    }

    // MARK: Layout

    private var itemWidth: CGFloat {
        let room = (bounds.width - Self.addWidth) / CGFloat(max(items.count, 1))
        return min(max(room, Self.widths.lowerBound), Self.widths.upperBound).rounded(.down)
    }

    override func layout() {
        super.layout()
        let total = itemWidth * CGFloat(items.count)
        let shown = min(total, bounds.width - Self.addWidth)
        scroll.frame = NSRect(x: 0, y: 0, width: max(0, shown), height: bounds.height)
        row.frame = NSRect(x: 0, y: 0, width: total, height: bounds.height)
        add.frame = NSRect(x: max(0, shown), y: 0, width: Self.addWidth, height: bounds.height)
        arrange()
    }

    private func arrange(except dragged: TabItemView? = nil) {
        for (i, item) in items.enumerated() where item !== dragged {
            item.frame = NSRect(x: CGFloat(i) * itemWidth, y: 0, width: itemWidth, height: bounds.height)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        Theme.current.color(.chrome).setFill()
        bounds.fill()
        Theme.current.color(.line).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }

    // MARK: Dragging

    private func drag(_ item: TabItemView, toX x: CGFloat) {
        item.frame.origin.x = min(max(0, x), row.frame.width - itemWidth)
        let target = min(items.count - 1, max(0, Int(item.frame.midX / itemWidth)))
        guard let from = items.firstIndex(where: { $0 === item }) else { return }
        if from != target {
            items.insert(items.remove(at: from), at: target)
            arrange(except: item)
        }
    }

    /// The items are already in their new order, so put them back first: the move itself
    /// belongs to whoever owns the tabs, who then calls `show`.
    private func drop(_ from: Int, _ to: Int) {
        items.insert(items.remove(at: to), at: from)
        if from == to { arrange() } else { onMove(from, to) }
    }
}
