import AppKit

/// Going up from a page to its tabs and on to the Drawbridge's button, and back down, with the arrows.
extension NSView {
    /// Up from the top of a page. False if there are no tabs above. Holding the key down stops at the top.
    @discardableResult
    func leaveUpwards() -> Bool {
        if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return false }
        return tryToPerform(#selector(MainWindowController.goToTabs(_:)), with: nil)
    }
}

extension MainWindowController {
    @objc func goToTabs(_ sender: Any?) { if finder != nil { tabs.bar.takeKeyboard() } }

    /// As a sidebar that is open, its search box is what is above the tabs.
    @objc func goToDrawbridgeButton(_ sender: Any?) {
        if drawbridge.isOpen { window?.makeFirstResponder(drawbridge.view.field) } else { layout.top.button.takeKeyboard() }
    }

    /// What nothing in the page took for itself, as in an empty tab.
    override func keyDown(with event: NSEvent) {
        if event.plainKey, event.specialKey == .upArrow, !event.isARepeat { goToTabs(nil) } else { super.keyDown(with: event) }
    }
}

extension TabBarView {
    /// The button that adds a tab comes after the last.
    private var addPlace: Int { count }

    override var acceptsFirstResponder: Bool { isTaking }

    func takeKeyboard() {
        cursor = selected
        isTaking = true
        window?.makeFirstResponder(self)
        isTaking = false
        showCursor()
    }

    override func resignFirstResponder() -> Bool {
        cursor = nil
        showCursor()
        return true
    }

    /// Rings what the keyboard is on: a tab, a loose page's spine, or the button.
    func showCursor() {
        if let now = cursor { cursor = min(now, addPlace) }
        for (n, item) in items.enumerated() { item.hasKeyboard = n == cursor }
        onCursor(items.isEmpty && cursor != addPlace ? cursor : nil)
        if let cursor, items.indices.contains(cursor) { items[cursor].scrollToVisible(items[cursor].bounds) }
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        guard let now = cursor else { return super.keyDown(with: event) }
        let held = event.modifierFlags.intersection([.command, .option, .control, .shift]), isOnTab = now < addPlace
        switch event.specialKey {
        case .leftArrow? where held.isEmpty, .rightArrow? where held.isEmpty:
            cursor = (now + (event.specialKey == .leftArrow ? addPlace : 1)) % (addPlace + 1)
            showCursor()
        case .leftArrow? where held == .option && isOnTab, .rightArrow? where held == .option && isOnTab:
            let to = now + (event.specialKey == .leftArrow ? -1 : 1)
            guard (0..<addPlace).contains(to) else { return }
            cursor = to
            onMove(now, to)
        case .upArrow? where held.isEmpty: if !event.isARepeat { tryToPerform(#selector(MainWindowController.goToDrawbridgeButton(_:)), with: nil) }
        case .downArrow? where held.isEmpty: onSelect(isOnTab ? now : selected)
        case .f10? where held == .shift && isOnTab, .menu? where isOnTab:
            if let menu = makeMenu(now) { OpenMenu.show(menu, under: items.indices.contains(now) ? convert(items[now].bounds, from: items[now]) : bounds, of: self) }
        default:
            guard held.isEmpty else { return super.keyDown(with: event) }
            switch event.charactersIgnoringModifiers {
            case "\u{1B}": onSelect(selected)
            case " ", "\r", "\u{3}":
                guard !event.isARepeat else { return }
                // The keyboard stays here, to go on along the tabs.
                if isOnTab { onPick(now) } else {
                    onNew()
                    cursor = selected
                    showCursor()
                }
            default: super.keyDown(with: event)
            }
        }
    }
}

extension DrawbridgeButton {
    override var acceptsFirstResponder: Bool { isTaking }

    func takeKeyboard() {
        isTaking = true
        window?.makeFirstResponder(self)
        isTaking = false
    }

    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

    override func keyDown(with event: NSEvent) {
        guard event.plainKey else { return super.keyDown(with: event) }
        func toPage() { tryToPerform(#selector(MainWindowController.focusEditor(_:)), with: nil) }
        if event.specialKey == .downArrow { tryToPerform(#selector(MainWindowController.goToTabs(_:)), with: nil); return }
        switch event.charactersIgnoringModifiers {
        case "\u{1B}": toPage()
        case " ", "\r", "\u{3}":
            guard !event.isARepeat else { return }
            // Closing the Drawbridge then goes back to the page.
            toPage()
            performClick(nil)
        default: super.keyDown(with: event)
        }
    }
}
