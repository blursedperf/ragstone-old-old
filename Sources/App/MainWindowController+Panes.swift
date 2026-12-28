import AppKit

/// The commands in the Panes menu. A menu item's tag says which side, or which way.
extension MainWindowController {
    private func side(_ sender: NSMenuItem) -> PaneTree.Side { PaneTree.Side(rawValue: sender.tag) ?? .right }

    @objc func splitPane(_ sender: NSMenuItem) { panes.split(side(sender)) }
    @objc func goToPane(_ sender: NSMenuItem) { panes.go(side(sender)) }
    @objc func moveTabToPane(_ sender: NSMenuItem) { panes.moveTab(side(sender)) }
    @objc func swapPane(_ sender: NSMenuItem) { panes.swap(side(sender)) }
    @objc func stepPane(_ sender: NSMenuItem) { panes.step(sender.tag) }

    /// Narrower, wider, shorter or taller, as the arrow in its shortcut points.
    @objc func resizePane(_ sender: NSMenuItem) {
        let side = side(sender)
        panes.resize(across: side.isAcross, by: side.isBefore ? -0.05 : 0.05)
    }

    @objc func equalisePanes(_ sender: Any?) { panes.equalise() }
    @objc func toggleLooseleaf(_ sender: Any?) { tabs.isLooseleaf.toggle() }
    @objc func zoomPane(_ sender: Any?) { panes.zoom() }
    @objc func rotatePanes(_ sender: Any?) { panes.rotate() }
    @objc func closePane(_ sender: Any?) { panes.closePane() }
    @objc func closeOtherPanes(_ sender: Any?) { panes.closeOtherPanes() }
    @objc func mergePanes(_ sender: Any?) { panes.merge() }
    @objc func closeOtherTabs(_ sender: Any?) { tabs.closeOthers(tabs.selected) }
    @objc func reopenClosedTab(_ sender: Any?) { 
        switch panes.takeClosed() {
        case .file(let url): show(url)
        case .planner: openPlanner(sender)
        case nil: NSSound.beep()
        }
    }

    /// Nil if the item is not one of these.
    func validatePaneItem(_ item: NSMenuItem) -> Bool? {
        let hasPanes = panes.panes.count > 1
        switch item.action {
        case #selector(splitPane(_:)): return panes.finder != nil
        case #selector(moveTabToPane(_:)): return panes.canMove(side(item))
        case #selector(goToPane(_:)), #selector(swapPane(_:)): return hasPanes && panes.tree.neighbour(of: panes.active, side(item)) != nil
        case #selector(toggleLooseleaf(_:)):
            item.state = tabs.isLooseleaf ? .on : .off
            return panes.finder != nil
        case #selector(zoomPane(_:)):
            item.state = panes.isZoomed ? .on : .off
            return hasPanes
        case #selector(stepPane(_:)), #selector(resizePane(_:)), #selector(equalisePanes(_:)), #selector(rotatePanes(_:)), #selector(closePane(_:)),
             #selector(closeOtherPanes(_:)), #selector(mergePanes(_:)): return hasPanes
        case #selector(closeOtherTabs(_:)): return tabs.tabs.count > 1
        case #selector(reopenClosedTab(_:)): return panes.hasClosed
        default: return nil
        }
    }
}
