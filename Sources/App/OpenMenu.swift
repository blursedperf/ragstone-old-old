import AppKit

/// A menu that is open, with any menus opened from it. The keyboard stays where it was, and what is typed goes to the
/// menu until it closes.
final class OpenMenu: NSObject {
    /// The one that is open.
    private(set) static var current: OpenMenu?

    struct Level { var list: MenuList, scroll: NSScrollView, panel: PopupPanel, from: Int? }
    private(set) weak var window: NSWindow?
    private(set) var levels: [Level] = []
    var monitor: Any?, waiting: Timer?
    var typed = "", lastTyped = Date.distantPast
    /// Where the mouse was when it opened.
    let start = NSEvent.mouseLocation

    /// The list the keys are for.
    var list: MenuList { levels.last!.list }
    var lists: [MenuList] { levels.map(\.list) }

    // MARK: Opening

    /// Under a button or a cell, at least as wide if it is a drop-down. The ticked row starts out chosen.
    static func show(_ menu: NSMenu, under box: NSRect, of view: NSView, isDropDown: Bool = false) {
        guard let window = view.window else { return }
        let place = window.convertToScreen(view.convert(box, to: nil))
        open(menu, beside: place, over: window, least: isDropDown ? box.width : 140) { $0.items.firstIndex { $0.state == .on } }
    }

    static func show(_ menu: NSMenu, under button: NSView, isDropDown: Bool = false) { show(menu, under: button.bounds, of: button, isDropDown: isDropDown) }

    /// Where the mouse was pressed.
    static func show(_ menu: NSMenu, at event: NSEvent) {
        guard let window = event.window else { return }
        open(menu, beside: NSRect(origin: window.convertPoint(toScreen: event.locationInWindow), size: .zero), over: window, least: 140) { _ in nil }
    }

    private static func open(_ menu: NSMenu, beside place: NSRect, over window: NSWindow, least: CGFloat, choosing first: (MenuList) -> Int?) {
        current?.close()
        guard menu.items.contains(where: { !$0.isHidden }) else { return }
        aim(menu, from: window)
        let new = OpenMenu(window)
        current = new
        new.add(menu, beside: place, from: nil, least: least)
        if let n = first(new.list), new.list.canChoose(n) { new.choose(n, in: 0, speaks: false) }
        new.watch()
    }

    /// Items for whatever has the keyboard go to what has it in this window, even if another app is in front.
    private static func aim(_ menu: NSMenu, from window: NSWindow) {
        for item in menu.items where item.target == nil {
            guard let action = item.action else { continue }
            var next: NSResponder? = window.firstResponder
            while let now = next, !now.responds(to: action) { next = now.nextResponder }
            item.target = next ?? NSApp.target(forAction: action, to: nil, from: item) as AnyObject?
        }
    }

    private init(_ window: NSWindow) { self.window = window }

    func add(_ menu: NSMenu, beside place: NSRect, from: Int?, least: CGFloat) {
        guard let window else { return }
        let list = MenuList(menu, least: least), scroll = NSScrollView(), depth = levels.count
        guard !list.items.isEmpty else { return }
        list.frame.size = list.size
        scroll.documentView = list
        scroll.drawsBackground = false
        scroll.scrollerStyle = .overlay
        scroll.useOwnScroller()
        scroll.verticalScrollElasticity = .none
        let panel = PopupPanel(scroll)
        list.onPoint = { [weak self] in self?.point(at: $0, in: depth) }
        list.onPress = { [weak self] in self?.press($0, in: depth) }
        levels.append(Level(list: list, scroll: scroll, panel: panel, from: from))
        let frame = Self.frame(list.size, beside: place, isInner: from != nil, on: (window.screen ?? .main)?.visibleFrame)
        // A scroll bar would lie over the ends of the rows.
        scroll.hasVerticalScroller = frame.height < list.size.height
        panel.appearance = window.appearance
        panel.show(frame, over: window)
    }

    /// Below what it is for, or above if there is more room there. An inner menu goes beside its row.
    static func frame(_ size: NSSize, beside place: NSRect, isInner: Bool, on screen: NSRect?) -> NSRect {
        let gap: CGFloat = isInner ? -2 : place.height == 0 ? 0 : 3
        guard let room = screen?.insetBy(dx: 6, dy: 6) else { return NSRect(x: place.minX, y: place.minY - gap - size.height, width: size.width, height: size.height) }
        var box = NSRect(origin: .zero, size: size)
        if isInner {
            box.size.height = min(size.height, room.height)
            box.origin.x = place.maxX + gap + size.width <= room.maxX ? place.maxX + gap : place.minX - gap - size.width
            box.origin.y = place.maxY + 4 - box.height
        } else {
            let below = place.minY - gap - room.minY, above = room.maxY - place.maxY - gap, isBelow = size.height <= below || below >= above
            box.size.height = min(size.height, max(80, isBelow ? below : above))
            box.origin = NSPoint(x: place.minX, y: isBelow ? place.minY - gap - box.height : place.maxY + gap)
        }
        box.origin.x = max(room.minX, min(box.minX, room.maxX - box.width))
        box.origin.y = max(room.minY, min(box.minY, room.maxY - box.height))
        return box
    }

    // MARK: Closing

    func close() {
        waiting?.invalidate()
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        NotificationCenter.default.removeObserver(self)
        while !levels.isEmpty { closeLast() }
        if Self.current === self { Self.current = nil }
    }

    func closeLast() { levels.removeLast().panel.hide() }
}
