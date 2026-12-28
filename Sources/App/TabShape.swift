import AppKit

/// Draws a row of tabs: notes along the top of the page, and slabs in the Drawbridge.
struct TabShape {
    let theme: Theme
    /// What the chosen tab runs into.
    var page = ThemeColor.background

    /// Space above the tabs, and at each end for the feet of a joined one.
    static let top: CGFloat = 4
    var side: CGFloat { theme.tabs.shape == .joined ? theme.tabs.corner + 1 : 4 }

    private var line: NSColor { theme.blend(.line, 0.8, into: .chrome) }

    /// The bar behind the tabs, with the line along its foot.
    func drawBar(_ bounds: NSRect) {
        theme.color(.chrome).setFill()
        bounds.fill()
        line.setFill()
        NSRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: 1).fill()
    }

    func draw(_ tabs: [NSRect], chosen: Int?, hovered: Int?) {
        if let hovered, hovered != chosen, tabs.indices.contains(hovered) {
            theme.blend(.text, 0.14, into: .chrome).setFill()
            pill(tabs[hovered]).fill()
        }
        if let chosen, tabs.indices.contains(chosen) {
            if theme.tabs.shape == .joined { join(tabs[chosen]) } else {
                theme.color(page).setFill()
                pill(tabs[chosen]).fill()
                line.setStroke()
                pill(tabs[chosen], by: 0.5).stroke()
            }
        }
        // Short lines between tabs, but not beside the chosen one or the one pointed at.
        theme.blend(.hairline, 0.75, into: .chrome).setFill()
        let clear = [chosen, hovered].compactMap { $0 }.flatMap { [$0, $0 + 1] }
        for (n, tab) in tabs.enumerated().dropFirst() where !clear.contains(n) {
            NSRect(x: tab.minX, y: tab.minY + (tab.height * 0.3).rounded(), width: 1, height: (tab.height * 0.4).rounded()).fill()
        }
    }

    /// Round what the keyboard is on.
    func ring(_ box: NSRect) {
        let ring = NSBezierPath(roundedRect: box.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4)
        ring.lineWidth = 2
        theme.color(.accent).setStroke()
        ring.stroke()
    }

    private func pill(_ tab: NSRect, by extra: CGFloat = 0) -> NSBezierPath {
        NSBezierPath(roundedRect: tab.insetBy(dx: 2 + extra, dy: 3 + extra), xRadius: max(theme.tabs.corner - 2, 0), yRadius: max(theme.tabs.corner - 2, 0))
    }

    /// Open at the bottom, where feet curve out into the line and the tab runs into the page.
    private func join(_ tab: NSRect) {
        let r = theme.tabs.corner, left = tab.minX + 0.5, right = tab.maxX - 0.5, foot = tab.minY + 0.5, top = tab.maxY - 0.5
        let edge = NSBezierPath()
        edge.move(to: NSPoint(x: left - r, y: foot))
        edge.appendArc(withCenter: NSPoint(x: left - r, y: foot + r), radius: r, startAngle: 270, endAngle: 0)
        edge.appendArc(withCenter: NSPoint(x: left + r, y: top - r), radius: r, startAngle: 180, endAngle: 90, clockwise: true)
        edge.appendArc(withCenter: NSPoint(x: right - r, y: top - r), radius: r, startAngle: 90, endAngle: 0, clockwise: true)
        edge.appendArc(withCenter: NSPoint(x: right + r, y: foot + r), radius: r, startAngle: 180, endAngle: 270)
        let fill = edge.copy() as! NSBezierPath
        fill.line(to: NSPoint(x: right + r, y: tab.minY))
        fill.line(to: NSPoint(x: left - r, y: tab.minY))
        fill.close()
        theme.color(page).setFill()
        fill.fill()
        line.setStroke()
        edge.stroke()
    }
}
