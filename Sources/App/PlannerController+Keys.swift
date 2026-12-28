import AppKit

/// Everything a click or a drag does in the planner, from the keyboard.
extension PlannerController {
    // MARK: Where the keyboard is

    /// What the keyboard can reach, from the top left.
    var stops: [PlannerStop] {
        PlannerStops.inside(bar) + (page.map(PlannerStops.inside) ?? [])
    }

    var focused: PlannerStop? {
        PlannerStops.focused(in: view)
    }

    func focus(_ stop: PlannerStop) {
        guard view.window?.makeFirstResponder(stop) == true else { return }
        stop.scrollToVisible(stop.place.insetBy(dx: -8, dy: -12))
    }

    private func go(_ way: PaneTree.Side) {
        if let focused {
            if let next = PlannerStops.next(from: focused, way, among: stops, in: view) { focus(next) } else if way == .up, focused.isDescendant(of: bar) { view.leaveUpwards() } else if way == .up { view.window?.makeFirstResponder(view) }
        } else if way.isAcross { step(way == .left ? -1 : 1) } else if let first = stops.first(where: { $0.isDescendant(of: bar) == (way == .up) }) { focus(first) }
    }

    private func tab(_ step: Int) {
        let stops = stops.filter { $0.isTabStop || $0 === focused }
        guard !stops.isEmpty else { return }
        let now = focused.flatMap { focused in stops.firstIndex { $0 === focused } }
        focus(stops[((now ?? (step > 0 ? -1 : stops.count)) + step + stops.count) % stops.count])
    }

    // MARK: Keys


    /// Keys that nothing in the planner took for itself.
    func handle(_ event: NSEvent) -> Bool {
        let shift = event.modifierFlags.contains(.shift)
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        if event.specialKey == .tab || event.specialKey == .backTab { tab(shift ? -1 : 1); return true }
        guard !shift else { return false }
        if let way = event.specialKey.flatMap({ PlannerStops.ways[$0] }) { go(way); return true }
        switch event.charactersIgnoringModifiers {
        case "t": goToToday()
        case "d": show(.day)
        case "w": show(.week)
        case "m": show(.month)
        case "\u{1B}" where focused != nil: view.window?.makeFirstResponder(view)
        default: return false
        }
        return true
    }

    /// Keys in a field that lead out of it.
    func leave(_ field: PlannerField, _ command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.cancelOperation(_:)): view.window?.makeFirstResponder(view)
        case #selector(NSResponder.moveUp(_:)): go(.up)
        case #selector(NSResponder.moveDown(_:)): go(.down)
        case #selector(NSResponder.insertTab(_:)): tab(1)
        case #selector(NSResponder.insertBacktab(_:)): tab(-1)
        default: return false
        }
        return true
    }

    /// Keys on a task or block: Space for its next state, Return to open it, and ⌥ with the arrows to move it.
    func key(_ event: NSEvent, on view: PlanItemView) -> Bool {
        let item = view.item, held = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if held.isEmpty {
            switch event.charactersIgnoringModifiers {
            case " " where item.task != nil: if !event.isARepeat { cycle(item) }
            case "\r", "\u{3}": open(item)
            default: return false
            }
            return true
        }
        guard held.contains(.option), held.isSubset(of: [.option, .shift]), let way = event.specialKey.flatMap({ PlannerStops.ways[$0] }) else { return false }
        let step = way.isBefore ? -1 : 1
        if way.isAcross {
            guard !held.contains(.shift) else { return false }
            move(item, PlanDrop(day: item.day + step))
        } else if mode == .week {
            move(item, PlanDrop(day: item.day + 7 * step))
        } else if let time = item.time {
            if held.contains(.shift) {
                retime(item, TimeRange(time.start, min(max(time.end + step * TimeRange.step, time.start + TimeRange.step), TimeRange.last)))
            } else { move(item, PlanDrop(day: item.day, time: .at(time.start + step * TimeRange.step))) }
        } else if let beside = (page as? DayPage)?.neighbour(of: item, step) {
            move(item, PlanDrop(day: item.day, beside: .init(item: beside, isAfter: step > 0)))
        }
        return true
    }
}
