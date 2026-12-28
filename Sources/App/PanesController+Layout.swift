import AppKit

/// Placing the panes, and the commands that split, move, size and close them.
extension PanesController {
    // MARK: Placing

    func arrange() {
        let box = view.bounds
        let (places, lines) = isZoomed ? ([active: box], []) : tree.layout(in: box, gap: 1)
        for (id, pane) in panes {
            pane.view.isHidden = places[id] == nil
            if let place = places[id], pane.view.frame != place { pane.view.frame = place }
        }
        while dividers.count > lines.count { dividers.removeLast().removeFromSuperview() }
        while dividers.count < lines.count {
            dividers.append(DividerView())
            view.addSubview(dividers[dividers.count - 1])
        }
        for (view, line) in zip(dividers, lines) {
            view.show(line)
            view.onMove = { [weak self] place in
                guard let self else { return }
                self.tree = self.tree.moving(line, to: place)
                self.arrange()
            }
            view.onDone = { [weak self] in self?.onChange() }
        }
    }

    // MARK: Splitting and moving

    /// Shows what this tab does in a new pane beside this one, at the same place.
    func split(_ side: PaneTree.Side) {
        guard finder != nil else { return }
        let from = current, tab = from.current, beside = active
        let id = makePane { tree.adding($0, beside: beside, side) }
        isZoomed = false
        use(id)
        current.update()
        if let item = tab.item {
            try? current.open(item)
            view.layoutSubtreeIfNeeded()
            current.current.match(tab)
        }
        current.current.focus()
    }

    /// Uses the next pane, or a new one, unless what is about to be opened is open already.
    func useBeside(for item: TabItem) {
        guard !allTabs.contains(where: { $0.item == item }) else { return }
        let from = active
        isZoomed = false
        let beside = tree.neighbour(of: from, .right) ?? tree.neighbour(of: from, .left)
        use(beside ?? makePane { tree.adding($0, beside: from, .right) })
        // As in Reedlight, what the planner opens lies side by side.
        if beside == nil { current.isLooseleaf = true }
        current.update()
    }

    func canMove(_ side: PaneTree.Side) -> Bool { current.tabs.count > 1 || tree.neighbour(of: active, side) != nil }

    /// Moves the current tab into the next pane that way, or into a new one.
    func moveTab(_ side: PaneTree.Side) {
        guard canMove(side) else { return }
        let from = active
        let to = tree.neighbour(of: from, side) ?? makePane { tree.adding($0, beside: from, side) }
        send(current.selected, from: from, to: to)
    }

    /// Moves a tab between panes. One that is left empty goes.
    func send(_ index: Int, from: Int, to: Int, at place: Int = .max) {
        guard from != to, let source = panes[from], let target = panes[to] else { return }
        isZoomed = false
        let isLast = source.tabs.count == 1, tab = source.take(index)
        target.put(tab, at: place)
        use(to)
        if isLast { remove(from) } else { changed() }
        target.current.focus()
    }

    // MARK: Going to a pane

    func go(to id: Int?) {
        guard let id, let pane = panes[id] else { return NSSound.beep() }
        use(id)
        pane.current.focus()
    }

    func go(_ side: PaneTree.Side) { go(to: tree.neighbour(of: active, side)) }

    /// The next pane in reading order, round the ends.
    func step(_ offset: Int) {
        let ids = tree.ids
        go(to: ids[((ids.firstIndex(of: active) ?? 0) + offset + ids.count) % ids.count])
    }

    // MARK: Sizes and places

    func resize(across: Bool, by amount: Double) {
        guard !isZoomed, let new = tree.resizing(active, across: across, by: amount) else { return NSSound.beep() }
        relay(new)
    }

    func swap(_ side: PaneTree.Side) {
        guard let other = tree.neighbour(of: active, side) else { return NSSound.beep() }
        relay(tree.swapping(active, other))
    }

    func equalise() { relay(tree.equalised) }
    func rotate() { relay(tree.rotating(around: active)) }

    private func relay(_ new: PaneTree) {
        tree = new
        changed()
    }

    func zoom() {
        isZoomed = !isZoomed && panes.count > 1
        changed()
    }

    // MARK: Closing

    func closePane() { current.closeAll() }

    func closeOtherPanes() {
        for pane in inOrder where pane !== current { pane.closeAll() }
    }

    /// Brings every tab into the pane in use. What is open in several is kept once.
    func merge() {
        let chosen = current.current
        for id in tree.ids where id != active {
            guard let pane = panes[id] else { continue }
            for _ in pane.tabs {
                let tab = pane.take(0)
                if tab.item != nil { current.put(tab, at: .max) }
            }
            remove(id)
        }
        show(chosen)
    }
}
