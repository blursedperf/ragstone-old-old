import AppKit

/// The drop-downs, and the way between them, the bar and the table from the keyboard.
extension DatabaseController {
    func togglePanel(_ kind: DatabasePanel.Kind) {
        finishTyping()
        let wasOpen = panel?.kind == kind
        closePanel()
        guard !wasOpen else { return }
        let new: DatabasePanel = kind == .filter ? FilterPanel(self) : SortPanel(self)
        view.addSubview(new.shade)
        view.addSubview(new)
        panel = new
        placePanel()
    }

    func closePanel() {
        guard let old = panel else { return }
        let hadKeyboard = PlannerStops.focused(in: old) != nil
        panel = nil
        (old as? FilterPanel)?.finish()
        old.shade.removeFromSuperview()
        old.removeFromSuperview()
        if hadKeyboard { focus(bar.button(old.kind.rawValue)) }
        place?.fit()
    }

    func placePanel() {
        guard let panel, let button = bar.button(panel.kind.rawValue) else { return }
        let size = panel.size(room: view.bounds.width - 16)
        panel.frame = NSRect(x: max(8, min(button.frame.minX, view.bounds.width - size.width - 8)), y: button.frame.maxY + 4, width: size.width, height: size.height)
        panel.shade.frame = panel.frame
    }

    /// What the notes' files have: their names, folders, tags or links.
    func fileValues(_ id: String) -> [String] {
        guard ["file.name", "file.folder", "file.tags", "file.links"].contains(id) else { return [] }
        let all = Set((host?.dataRows ?? []).flatMap { row in
            switch id {
            case "file.tags": row.tags
            case "file.folder": row.folder.isEmpty ? [] : [row.folder]
            // Any note can be linked to.
            default: [row.name]
            }
        })
        return all.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    // MARK: Keys

    func focus(_ stop: PlannerStop?) { if let stop { view.window?.makeFirstResponder(stop) } }
    private func toTable(heading: Bool = false) {
        closePanel()
        view.window?.makeFirstResponder(stop)
        if heading, !isBoard { grid.go(to: .init(line: -1, column: grid.place.column)) }
    }

    /// Keys that nothing here took for itself.
    func handle(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        let isBack = event.specialKey == .backTab
        if let panel, let now = PlannerStops.focused(in: panel) {
            if event.specialKey == .tab || isBack { tab(in: panel, from: now, isBack ? -1 : 1); return true }
            if event.charactersIgnoringModifiers == "\u{1B}" { giveUp(panel); return true }
            guard let way = event.specialKey.flatMap({ PlannerStops.ways[$0] }) else { return false }
            go(way, in: panel, from: now)
            return true
        }
        if let now = PlannerStops.focused(in: bar) {
            if event.charactersIgnoringModifiers == "\u{1B}", panel != nil { closePanel(); return true }
            let stops = PlannerStops.inside(bar), at = stops.firstIndex { $0 === now } ?? 0
            switch event.specialKey {
            case .leftArrow?: focus(stops[(at + stops.count - 1) % stops.count])
            case .rightArrow?: focus(stops[(at + 1) % stops.count])
            case .downArrow? where panel?.kind.rawValue == now.key: focus(panel.flatMap { PlannerStops.inside($0).first })
            case .upArrow?: if let place { place.leave(after: false) } else { view.leaveUpwards() }
            case .downArrow?, .tab?: if isUnread { place?.leave(after: true) } else { toTable() }
            case .backTab?: toTable(heading: true)
            default: return false
            }
            return true
        }
        guard view.window?.firstResponder === stop else { return false }
        // Down from the last row or card, or Tab from the last cell.
        if event.specialKey == .downArrow || (event.specialKey == .tab && !isBoard && place != nil) { place?.leave(after: true); return true }
        // Up from the headings or the top card. A board has no cells for Tab to go through.
        guard event.specialKey == .upArrow || isBack || (isBoard && event.specialKey == .tab) else { return false }
        focus(bar.button("filter"))
        return true
    }

    private func giveUp(_ panel: DatabasePanel) {
        let button = bar.button(panel.kind.rawValue)
        closePanel()
        focus(button)
    }

    private func tab(in panel: DatabasePanel, from now: PlannerStop, _ step: Int) {
        let stops = PlannerStops.inside(panel), next = (stops.firstIndex { $0 === now } ?? 0) + step
        if stops.indices.contains(next) { focus(stops[next]) } else if step < 0 { giveUp(panel) } else { toTable() }
    }

    private func go(_ way: PaneTree.Side, in panel: DatabasePanel, from now: PlannerStop) {
        // Across stays in its row, and up or down leaves it.
        let stops = PlannerStops.inside(panel)
        let row = { (stop: PlannerStop) in stop.convert(stop.bounds, to: panel).midY }
        let near = stops.filter { way.isAcross ? abs(row($0) - row(now)) < 8 : abs(row($0) - row(now)) >= 8 }
        if let next = PlannerStops.next(from: now, way, among: near, in: panel) { focus(next) } else if way == .up { focus(bar.button(panel.kind.rawValue)) } else if way == .down { toTable() }
    }

    /// Keys in a drop-down's field that lead out of it. Left and right do so from its ends.
    func leave(_ field: PlannerField, _ command: Selector) -> Bool {
        guard let panel else { return false }
        let caret = field.currentEditor()?.selectedRange ?? NSRange()
        switch command {
        case #selector(NSResponder.cancelOperation(_:)): giveUp(panel)
        case #selector(NSResponder.moveUp(_:)): go(.up, in: panel, from: field)
        case #selector(NSResponder.moveDown(_:)): go(.down, in: panel, from: field)
        case #selector(NSResponder.moveLeft(_:)) where NSMaxRange(caret) == 0: go(.left, in: panel, from: field)
        case #selector(NSResponder.moveRight(_:)) where caret.location == field.stringValue.utf16.count: go(.right, in: panel, from: field)
        case #selector(NSResponder.insertTab(_:)): tab(in: panel, from: field, 1)
        case #selector(NSResponder.insertBacktab(_:)): tab(in: panel, from: field, -1)
        default: return false
        }
        return true
    }
}
