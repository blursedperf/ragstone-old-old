import AppKit

/// The mouse and the keys while a menu is open, and the clicks that open one.
extension OpenMenu {
    /// Shows the menu of what was clicked with the other button, or with ⌃, or of the nearest thing round it that has one.
    static func take(_ event: NSEvent, in window: NSWindow) -> Bool {
        guard event.type == .rightMouseDown || event.type == .leftMouseDown && event.modifierFlags.contains(.control) else { return false }
        var view = window.contentView?.superview?.hitTest(event.locationInWindow)
        while let now = view {
            // The system's own views have menus that look words up or share them. An empty menu stops the search.
            if Bundle(for: type(of: now)) == .main, let menu = now.menu(for: event) {
                show(menu, at: event)
                return true
            }
            view = now.superview
        }
        return false
    }

    func watch() {
        let centre = NotificationCenter.default
        centre.addObserver(self, selector: #selector(left), name: NSApplication.didResignActiveNotification, object: nil)
        for name in [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification, NSWindow.didResizeNotification, NSWindow.willMoveNotification] {
            centre.addObserver(self, selector: #selector(left), name: name, object: window)
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .rightMouseDragged, .rightMouseUp, .leftMouseUp, .scrollWheel]) { [weak self] event in
            self.map { $0.passes(event) } ?? true ? event : nil
        }
    }

    @objc private func left() { close() }

    /// Whether the event goes on to where it was going.
    private func passes(_ event: NSEvent) -> Bool {
        let isInside = levels.contains { $0.panel === event.window }
        switch event.type {
        case .keyDown: return !press(event)
        case .scrollWheel, .leftMouseUp: return isInside || event.type == .leftMouseUp
        case .rightMouseDragged:
            // Held down, dragged to a row and let go there.
            if let at = under(NSEvent.mouseLocation) { at.list.onPoint(at.row) }
            return false
        case .rightMouseUp:
            let end = NSEvent.mouseLocation
            if hypot(end.x - start.x, end.y - start.y) > 4, let at = under(end), let row = at.row { at.list.onPress(row) }
            return false
        default:
            if !isInside { close() }
            return isInside
        }
    }

    private func under(_ place: NSPoint) -> (list: MenuList, row: Int?)? {
        for level in levels.reversed() where level.panel.frame.contains(place) {
            return (level.list, level.list.row(at: level.list.convert(level.panel.convertPoint(fromScreen: place), from: nil)))
        }
        return nil
    }

    // MARK: Choosing

    func point(at row: Int?, in depth: Int) {
        guard levels.indices.contains(depth) else { return }
        waiting?.invalidate()
        // Off to the side is the way to an inner menu, whose row stays chosen.
        guard let row else {
            if levels.count - 1 == depth { levels[depth].list.chosen = nil }
            return
        }
        choose(row, in: depth, speaks: false)
        guard levels.count - 1 > depth ? levels[depth + 1].from != row : levels[depth].list.items[row].hasSubmenu else { return }
        waiting = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in
            guard let self, self.levels.indices.contains(depth), self.levels[depth].list.chosen == row else { return }
            while self.levels.count - 1 > depth { self.closeLast() }
            self.openInner(row, in: depth)
        }
    }

    func choose(_ row: Int, in depth: Int, speaks: Bool = true) {
        let list = levels[depth].list
        guard list.chosen != row else { return }
        list.chosen = row
        guard speaks || list.visibleRect.isEmpty || !list.visibleRect.contains(list.frame(of: row)) else { return }
        list.scrollToVisible(list.frame(of: row).insetBy(dx: 0, dy: -4))
        if speaks { say(list.items[row]) }
    }

    /// The menu never has the keyboard, so VoiceOver has to be told what an arrow went to.
    private func say(_ item: NSMenuItem) {
        let words = [item.title, item.state == .on ? "ticked" : "", item.hasSubmenu ? "submenu" : ""].filter { !$0.isEmpty }.joined(separator: ", ")
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: words, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    @discardableResult
    func openInner(_ row: Int, in depth: Int) -> Bool {
        let list = levels[depth].list
        guard list.canChoose(row), let inner = list.items[row].submenu, let panel = list.window else { return false }
        // Beside the whole menu, and level with the row.
        var place = panel.convertToScreen(list.convert(list.frame(of: row), to: nil))
        (place.origin.x, place.size.width) = (panel.frame.minX, panel.frame.width)
        add(inner, beside: place, from: row, least: 120)
        return levels.count - 1 > depth
    }

    func press(_ row: Int, in depth: Int) {
        let item = levels[depth].list.items[row]
        if item.hasSubmenu {
            while levels.count - 1 > depth { closeLast() }
            openInner(row, in: depth)
            return
        }
        close()
        if let action = item.action { NSApp.sendAction(action, to: item.target, from: item) }
    }

    // MARK: Keys

    /// Takes every key but those with ⌘, which close the menu and go on.
    func press(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) {
            close()
            return false
        }
        let depth = levels.count - 1, now = list.chosen
        func go(_ row: Int?) { if let row { choose(row, in: depth) } }
        switch event.specialKey {
        case .downArrow?: go(list.next(from: now, 1))
        case .upArrow?: go(list.next(from: now, -1))
        case .home?, .pageUp?: go(list.next(from: nil, 1))
        case .end?, .pageDown?: go(list.next(from: nil, -1))
        case .rightArrow?: if let now, openInner(now, in: depth) { list.next(from: nil, 1).map { choose($0, in: depth + 1) } }
        case .leftArrow?: if depth > 0 { closeLast() }
        case .carriageReturn?, .enter?, .newline?: if let now { press(now, in: depth) }
        case .tab?, .backTab?: close()
        default:
            let key = event.characters ?? ""
            if key == "\u{1B}" { depth > 0 ? closeLast() : close() } else if key == " ", typed.isEmpty || Date().timeIntervalSince(lastTyped) > 1 {
                if let now { press(now, in: depth) }
            } else if let first = key.unicodeScalars.first, first.value > 31 { find(key, depth) }
        }
        return true
    }

    /// Goes to the next row that starts with what is typed.
    private func find(_ key: String, _ depth: Int) {
        typed = Date().timeIntervalSince(lastTyped) > 1 ? key : typed + key
        lastTyped = Date()
        if let row = list.next(from: list.chosen, startingWith: typed) { choose(row, in: depth) }
    }
}
