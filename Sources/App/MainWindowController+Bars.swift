import AppKit

/// The bars at the top and bottom of the window.
extension MainWindowController {
    func setUpBars() {
        layout.top.button.target = self
        layout.top.button.action = #selector(toggleDrawbridge(_:))
        let bottom = layout.bottom
        bottom.folder.target = self
        bottom.folder.action = #selector(showFolderMenu(_:))
        bottom.settings.action = #selector(AppDelegate.showSettings(_:))
        bottom.due.target = self
        bottom.due.action = #selector(showTasks(_:))
        NotificationCenter.default.addObserver(self, selector: #selector(textChanged), name: NSText.didChangeNotification, object: nil)
        showDrawbridgeButton()
        updateBottomBar()
    }

    func showDrawbridgeButton() {
        let button = layout.top.button
        button.keys = ShortcutStore.shared.shortcut(for: "app:drawbridge")?.symbols ?? ""
        button.symbol = drawbridge.isDocked ? "sidebar.\(drawbridge.position.rawValue)" : drawbridge.isOpen ? "chevron.up" : "chevron.down"
        button.toolTip = drawbridge.isOpen && !drawbridge.isDocked ? "Close the Drawbridge" : "Open the Drawbridge"
    }

    /// Waits for a pause in the typing, because counting a long note takes a moment.
    @objc private func textChanged(_ notification: Notification) {
        guard notification.object as? NSTextView === editor.textView else { return }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(updateBottomBar), object: nil)
        perform(#selector(updateBottomBar), with: nil, afterDelay: 0.4)
    }

    @objc func updateBottomBar() {
        var count = ""
        if editor.note != nil {
            let length = WordCount(editor.textView.string)
            count = "\(length.words.formatted()) word\(length.words == 1 ? "" : "s") · \(length.characters.formatted()) character\(length.characters == 1 ? "" : "s")"
        }
        let today = Day.today()
        let due = indexer?.index.taskItems().filter { !$0.isClosed && ($0.fields.due.map { $0 <= today } ?? false) }.count ?? 0
        layout.bottom.show(folder: tabs.finder?.root.lastPathComponent, count: count, due: due)
    }

    @objc private func showFolderMenu(_ sender: NSButton) {
        let menu = NSMenu()
        menu.addItem(withTitle: "Choose Folder…", action: #selector(chooseFolder(_:)), keyEquivalent: "").target = self
        if tabs.finder != nil { menu.addItem(withTitle: "Show in Finder", action: #selector(showFolderInFinder), keyEquivalent: "").target = self }
        menu.popUp(positioning: menu.items.last, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
    }

    @objc private func showFolderInFinder() {
        if let root = tabs.finder?.root { NSWorkspace.shared.activateFileViewerSelecting([root]) }
    }

    // MARK: Where the Drawbridge goes

    @objc func placeDrawbridge(_ sender: NSMenuItem) { drawbridge.move(to: DrawbridgePosition.allCases[sender.tag]) }

    func placeItem(_ item: NSMenuItem) -> Bool {
        item.state = drawbridge.position.tag == item.tag ? .on : .off
        return true
    }
}
