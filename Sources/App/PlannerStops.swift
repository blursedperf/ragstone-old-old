import AppKit

/// Finds the way between things that take the keyboard, in the planner and in a database's bar and drop-downs.
enum PlannerStops {
    static let ways: [NSEvent.SpecialKey: PaneTree.Side] = [.leftArrow: .left, .rightArrow: .right, .upArrow: .up, .downArrow: .down]

    /// Those in a view, in order.
    static func inside(_ view: NSView) -> [PlannerStop] {
        view.subviews.flatMap { child -> [PlannerStop] in child.isHidden ? [] : ((child as? PlannerStop).map { [$0] } ?? []) + inside(child) }
    }

    /// What has the keyboard. In a field, that is its editor.
    static func focused(in view: NSView) -> PlannerStop? {
        let holder = view.window?.firstResponder
        let stop = (holder as? NSTextView)?.delegate as? PlannerField ?? holder as? PlannerStop
        return stop?.isDescendant(of: view) == true ? stop : nil
    }

    /// The nearest that way.
    static func next(from stop: PlannerStop, _ way: PaneTree.Side, among stops: [PlannerStop], in view: NSView) -> PlannerStop? {
        func place(_ stop: PlannerStop) -> NSRect { stop.convert(stop.place, to: view) }
        func gap(_ a: ClosedRange<CGFloat>, _ b: ClosedRange<CGFloat>) -> CGFloat { max(0, max(a.lowerBound - b.upperBound, b.lowerBound - a.upperBound)) }
        let from = place(stop)
        return stops.filter { $0 !== stop }.compactMap { other -> (PlannerStop, CGFloat)? in
            let to = place(other)
            let ahead = switch way {
            case .left: from.minX - to.maxX
            case .right: to.minX - from.maxX
            case .up: from.minY - to.maxY
            case .down: to.minY - from.maxY
            }
            guard ahead > -4 else { return nil }
            let aside = way.isAcross ? gap(from.minY...from.maxY, to.minY...to.maxY) : gap(from.minX...from.maxX, to.minX...to.maxX)
            let off = way.isAcross ? abs(from.midY - to.midY) : abs(from.minX - to.minX)
            return (other, ahead + 3 * aside + off / 10)
        }.min { $0.1 < $1.1 }?.0
    }
}
