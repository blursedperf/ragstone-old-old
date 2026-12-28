import AppKit

/// The rows of one menu, drawn in the theme's colours.
final class MenuList: NSView, PointerView {
    private static let line: CGFloat = 26, gap: CGFloat = 9, label: CGFloat = 24, pad: CGFloat = 4, mostWidth: CGFloat = 380

    let items: [NSMenuItem]
    /// The top and height of each.
    private var places: [(y: CGFloat, height: CGFloat)] = []
    private let start: CGFloat, hasTicks: Bool, hasPictures: Bool
    private(set) var size = NSSize.zero
    /// The row that Return would choose.
    var chosen: Int? { didSet { if chosen != oldValue { needsDisplay = true } } }
    var onPoint: (Int?) -> Void = { _ in }
    var onPress: (Int) -> Void = { _ in }

    init(_ menu: NSMenu, least: CGFloat) {
        // Turns each item on or off, and ticks it, as it would for a menu of the system's.
        menu.update()
        items = menu.items.filter { !$0.isHidden }
        hasTicks = items.contains { $0.state != .off }
        hasPictures = items.contains { Self.picture($0) != nil }
        start = 10 + (hasTicks ? 20 : 0) + (hasPictures ? 22 : 0)
        super.init(frame: .zero)
        var y = Self.pad, width = least
        for item in items {
            let height = item.isSeparatorItem ? Self.gap : item.isSectionHeader ? Self.label : Self.line
            places.append((y, height))
            y += height
            let keys = Self.keys(item)
            width = max(width, start + words(item).size().width.rounded(.up) + (keys.isEmpty ? 0 : keyText(keys, .faint).size().width + 24) + (item.hasSubmenu ? 24 : 0) + 14)
        }
        size = NSSize(width: min(width + 2 * Self.pad, Self.mostWidth).rounded(.up), height: y + Self.pad)
        setAccessibilityRole(.menu)
        setAccessibilityChildren(items.indices.filter { !items[$0].isSeparatorItem }.map { MenuRow(self, $0) })
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    // MARK: Rows

    func canChoose(_ n: Int) -> Bool { items.indices.contains(n) && items[n].isEnabled && !items[n].isSeparatorItem && !items[n].isSectionHeader }

    func frame(of n: Int) -> NSRect { NSRect(x: Self.pad, y: places[n].y, width: bounds.width - 2 * Self.pad, height: places[n].height) }

    func row(at point: NSPoint) -> Int? { bounds.contains(point) ? items.indices.first { frame(of: $0).contains(point) && canChoose($0) } : nil }

    /// The next that can be chosen, going round at the ends.
    func next(from n: Int?, _ step: Int) -> Int? {
        let all = items.indices.filter(canChoose)
        guard let n, let at = all.firstIndex(of: n) else { return step > 0 ? all.first : all.last }
        return all[(at + step + all.count) % all.count]
    }

    /// The next that starts with what was typed.
    func next(from n: Int?, startingWith typed: String) -> Int? {
        let fit = items.indices.filter { canChoose($0) && items[$0].title.range(of: typed, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil }
        if let n, typed.count > 1, fit.contains(n) { return n }
        return fit.first { $0 > n ?? -1 } ?? fit.first
    }

    // MARK: Drawing

    private static func command(_ item: NSMenuItem) -> Command? { item is WorkItem ? nil : CommandList.all.first { $0.action == item.action && $0.tag == item.tag } }

    /// The shortcut, for an item that is also a command.
    static func keys(_ item: NSMenuItem) -> String { command(item).flatMap { ShortcutStore.shared.shortcut(for: $0)?.symbols } ?? "" }

    /// The system gives some commands a picture and others none, so none are shown.
    private static func picture(_ item: NSMenuItem) -> NSImage? { command(item) == nil ? item.image : nil }

    private func words(_ item: NSMenuItem, _ color: NSColor = .black) -> NSAttributedString {
        item.isSectionHeader ? PlannerLook.text(item.title, PlannerLook.font(11, .semibold), color) : PlannerLook.text(item.title, PlannerLook.font(12, item.state == .on ? .medium : .regular), color)
    }

    private func keyText(_ keys: String, _ role: ThemeColor) -> NSAttributedString { PlannerLook.text(keys, PlannerLook.font(11), theme.color(role)) }

    override func draw(_ dirtyRect: NSRect) {
        for n in items.indices where frame(of: n).intersects(dirtyRect) { draw(n, frame(of: n)) }
    }

    private func draw(_ n: Int, _ box: NSRect) {
        let item = items[n], theme = theme
        if item.isSeparatorItem {
            theme.color(.hairline).setFill()
            return NSRect(x: box.minX + 8, y: box.midY.rounded(), width: box.width - 16, height: 1).fill()
        }
        let isChosen = n == chosen
        if isChosen { PlannerLook.highlight(box.insetBy(dx: 0, dy: 1), theme) }
        let faded: CGFloat = item.isEnabled || item.isSectionHeader ? 1 : 0.45
        func color(_ role: ThemeColor) -> NSColor { theme.color(role).withAlphaComponent(theme.color(role).alphaComponent * faded) }
        var x = box.minX + 8
        if hasTicks {
            if item.state != .off { PlannerLook.draw(symbol: item.state == .on ? "checkmark" : "minus", in: NSRect(x: x, y: box.minY, width: 14, height: box.height), size: 10, color(.accent)) }
            x += 20
        }
        if hasPictures {
            if let image = Self.picture(item) {
                let place = NSRect(x: x + ((16 - image.size.width) / 2).rounded(), y: box.midY - image.size.height / 2, width: image.size.width, height: image.size.height)
                let look = NSImage.SymbolConfiguration(hierarchicalColor: color(isChosen ? .accent : .secondary))
                (image.isTemplate ? image.withSymbolConfiguration(look) ?? image : image).draw(in: place, from: .zero, operation: .sourceOver, fraction: faded, respectFlipped: true, hints: nil)
            }
            x += 22
        }
        var end = box.maxX - 10
        if item.hasSubmenu {
            PlannerLook.draw(symbol: "chevron.right", in: NSRect(x: end - 10, y: box.minY, width: 10, height: box.height), size: 9, color(.secondary))
            end -= 20
        }
        let keys = Self.keys(item)
        if !keys.isEmpty {
            let shown = keyText(keys, isChosen ? .text : .secondary), size = shown.size()
            shown.draw(at: NSPoint(x: end - size.width, y: (box.midY - size.height / 2).rounded()))
            end -= size.width + 16
        }
        let title = words(item, color(item.isSectionHeader ? .secondary : .text)), height = title.size().height
        title.draw(in: NSRect(x: x, y: (box.midY - height / 2).rounded(), width: max(0, end - x), height: height))
    }

    // MARK: The mouse

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        super.updateTrackingAreas()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseMoved(with event: NSEvent) { onPoint(row(at: convert(event.locationInWindow, from: nil))) }
    override func mouseDragged(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) { onPoint(nil) }
    override func mouseDown(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseUp(with event: NSEvent) { if let n = row(at: convert(event.locationInWindow, from: nil)) { onPress(n) } }
    func pointer(at point: NSPoint, command: Bool) -> NSCursor? { row(at: point) == nil ? .arrow : .pointingHand }
}

/// A row, for VoiceOver.
private final class MenuRow: NSAccessibilityElement {
    private weak var list: MenuList?
    private let n: Int

    init(_ list: MenuList, _ n: Int) {
        (self.list, self.n) = (list, n)
        super.init()
        let item = list.items[n]
        setAccessibilityParent(list)
        setAccessibilityRole(item.isSectionHeader ? .staticText : .menuItem)
        setAccessibilityLabel(item.state == .on ? item.title + ", ticked" : item.title)
        setAccessibilityEnabled(list.canChoose(n))
    }

    override func accessibilityFrame() -> NSRect { list.map { list in list.window?.convertToScreen(list.convert(list.frame(of: n), to: nil)) ?? .zero } ?? .zero }
    override func isAccessibilityFocused() -> Bool { list?.chosen == n }
    override func accessibilityPerformPress() -> Bool {
        guard let list, list.canChoose(n) else { return false }
        list.onPress(n)
        return true
    }
}
