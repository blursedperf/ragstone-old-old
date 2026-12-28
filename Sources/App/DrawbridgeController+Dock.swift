import AppKit

/// Keeping the Drawbridge as a tray or as a sidebar.
extension DrawbridgeController {
    var isDocked: Bool { position != .top }

    /// Whether what is typed goes to the Drawbridge.
    var hasKeyboard: Bool { view.field.currentEditor() != nil }

    static func savedPosition() -> DrawbridgePosition {
        Session.defaults.string(forKey: "drawbridgePosition").flatMap(DrawbridgePosition.init) ?? .top
    }

    func setUpDock() {
        dock.onUnfold = { [weak self] in self?.unfold(focusing: true) }
        dock.onChoose = { [weak self] slab in
            self?.unfold(focusing: true)
            self?.show(slab)
        }
        dock.fold(Session.defaults.bool(forKey: "drawbridgeFolded"))
        view.onPosition = { [weak self] in self?.move(to: $0) }
        view.onClose = { [weak self] in self?.close() }
        settle()
    }

    /// Moves it, and leaves it open.
    func move(to new: DrawbridgePosition) {
        guard new != position else { return }
        let window = home
        close()
        position = new
        Session.defaults.set(new.rawValue, forKey: "drawbridgePosition")
        settle()
        if let window { open(over: window) }
    }

    /// Puts the view where it belongs.
    private func settle() {
        view.show(position)
        if isDocked { dock.hold(view) } else { holdInPanel() }
        onMove(position)
        if isDocked, !dock.isFolded { show() }
    }

    func unfold(focusing: Bool) {
        dock.fold(false)
        Session.defaults.set(false, forKey: "drawbridgeFolded")
        onMove(position)
        show()
        if focusing { view.window?.makeFirstResponder(view.field) }
    }

    func foldAway() {
        let hadKeyboard = hasKeyboard
        dock.fold(true)
        Session.defaults.set(true, forKey: "drawbridgeFolded")
        onMove(position)
        if hadKeyboard { onLeave() }
    }

    /// For the button and its shortcut. A sidebar that is open but not in use is given the
    /// keyboard first, and folded the next time.
    func toggle(over window: NSWindow) {
        if isOpen, !isDocked || hasKeyboard { close() } else { open(over: window) }
    }

    /// Something was chosen: a tray goes away, and a sidebar gives the keyboard back to the note.
    func leave() {
        guard isDocked else { return close() }
        type("")
        onLeave()
    }

    /// Shows a folder on the Coffer slab, with it and what holds it open.
    func reveal(_ path: String) {
        show(.coffer)
        var folder = path
        while !folder.isEmpty {
            openFolders.insert(folder)
            folder = FolderMap.folder(folder)
        }
        show()
        let row = rows.firstIndex { if case .result(let r) = $0, case .fold(path) = r.action { true } else { false } }
        if let row { select(row, step: 1) }
    }
}
