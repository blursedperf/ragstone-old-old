import AppKit

/// Dragging a tab out of its bar: into another pane, or to an edge to make a new one.
extension PanesController {
    enum Drop: Equatable {
        /// Between the tabs of another pane.
        case tab(Int, at: Int)
        /// Into a pane (nil), or into a new one at a side of it.
        case pane(Int, PaneTree.Side?)
        /// Into a new pane along a side of the window.
        case window(PaneTree.Side)
    }

    /// Where a tab let go at `point` would go. Nil if it would stay where it is.
    func drop(from: Int, at point: NSPoint) -> Drop? {
        let isAlone = panes[from]?.tabs.count == 1
        guard view.bounds.contains(point), !(isAlone && panes.count == 1) else { return nil }
        let over = panes.first { !$0.value.view.isHidden && $0.value.view.frame.contains(point) }
        if let (id, pane) = over, id != from {
            let place = pane.bar.convert(point, from: view)
            if pane.bar.bounds.contains(place) { return .tab(id, at: pane.bar.showsTabs ? pane.bar.gap(at: place.x).index : pane.tabs.count) }
        }
        if let (id, pane) = over, let gap = pane.area.gap(at: pane.area.convert(point, from: view)) { return .tab(id, at: gap.index) }
        let edge: CGFloat = 24, box = view.bounds
        if !isZoomed {
            if point.x < edge { return .window(.left) }
            if box.maxX - point.x < edge { return .window(.right) }
            if box.maxY - point.y < edge { return .window(.down) }
            // Below the bar of a pane at the top, past where a drag along the bar may stray.
            if let pane = over?.value, pane.view.frame.minY < 1, point.y < TabBarView.height * 2 + edge { return .window(.up) }
        }
        guard let (id, pane) = over else { return nil }
        let page = NSRect(x: pane.view.frame.minX, y: pane.view.frame.minY + TabBarView.height, width: pane.view.frame.width, height: pane.view.frame.height - TabBarView.height)
        let x = (point.x - page.minX) / page.width, y = (point.y - page.minY) / page.height
        let side: PaneTree.Side? = x < 0.25 ? .left : x > 0.75 ? .right : y < 0.25 ? .up : y > 0.75 ? .down : nil
        // Its own pane already has it, and a pane with one tab can't be split with that tab.
        if id == from, side == nil || isAlone { return nil }
        return .pane(id, side)
    }

    func carry(from: Int, _ index: Int, to point: NSPoint?) {
        guard let point, let drop = drop(from: from, at: view.convert(point, from: nil)) else { return dropMark.removeFromSuperview() }
        dropMark.isLine = false
        switch drop {
        case .tab(let id, _):
            guard let pane = panes[id] else { return }
            let bar = pane.bar, area = pane.area
            if let gap = area.gap(at: area.convert(point, from: nil)) {
                dropMark.isLine = true
                dropMark.frame = view.convert(NSRect(x: min(max(gap.x - 1, 0), area.bounds.width - 3), y: 0, width: 3, height: area.bounds.height), from: area)
                break
            }
            let x = bar.gap(at: bar.convert(point, from: nil).x).x
            dropMark.isLine = true
            dropMark.frame = view.convert(NSRect(x: x - 1, y: 4, width: 2, height: bar.bounds.height - 8), from: bar)
        case .pane(let id, let side): dropMark.frame = Self.half(panes[id]?.view.frame ?? .zero, side)
        case .window(let side): dropMark.frame = Self.half(view.bounds, side)
        }
        view.addSubview(dropMark) // In front of everything.
    }

    private static func half(_ box: NSRect, _ side: PaneTree.Side?) -> NSRect {
        var half = box
        if let side {
            if side.isAcross { half.size.width /= 2 } else { half.size.height /= 2 }
            if side == .right { half.origin.x = box.midX }
            if side == .down { half.origin.y = box.midY }
        }
        return half.insetBy(dx: 3, dy: 3)
    }

    func release(from: Int, _ index: Int, at point: NSPoint) {
        dropMark.removeFromSuperview()
        switch drop(from: from, at: view.convert(point, from: nil)) {
        case .tab(from, let place): panes[from]?.move(index, to: place > index ? place - 1 : place)
        case .tab(let id, let place): send(index, from: from, to: id, at: place)
        case .pane(let id, nil): send(index, from: from, to: id)
        case .pane(let id, let side?): send(index, from: from, to: makePane { tree.adding($0, beside: id, side) })
        case .window(let side): send(index, from: from, to: makePane { tree.adding($0, along: side) })
        case nil: break
        }
    }
}

/// Shows where a carried tab would land: a line between tabs, or the area it would fill.
final class DropMark: NSView {
    var isLine = false { didSet { needsDisplay = true } }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let color = Theme.current.color(.accent)
        if isLine {
            color.setFill()
            return bounds.fill()
        }
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        shape.lineWidth = 2
        color.withAlphaComponent(0.16).setFill()
        shape.fill()
        color.setStroke()
        shape.stroke()
    }
}
