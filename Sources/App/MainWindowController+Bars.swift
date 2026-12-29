import AppKit

/// The bars at the top and bottom of the window.
extension MainWindowController {
    func setUpBars() {
        layout.top.button.target = self
        layout.top.button.action = #selector(toggleDrawbridge(_:))
        layout.top.coffer.target = self
        layout.top.coffer.action = #selector(showCofferMenu(_:))
        let bottom = layout.bottom
        bottom.settings.action = #selector(AppDelegate.showSettings(_:))
        bottom.due.target = self
        bottom.due.action = #selector(showTasks(_:))
        NotificationCenter.default.addObserver(self, selector: #selector(textChanged), name: NSText.didChangeNotification, object: nil)
        setUpCitations()
        showDrawbridgeButton()
        updateBottomBar()
    }

    func showDrawbridgeButton() {
        let button = layout.top.button
        button.keys = ShortcutStore.shared.shortcut(for: "app:drawbridge")?.symbols ?? ""
        button.symbol = drawbridge.isDocked ? "sidebar.\(drawbridge.position.rawValue)" : drawbridge.isOpen ? "chevron.up" : "chevron.down"
        button.tip = drawbridge.isOpen && !drawbridge.isDocked ? "Close the Drawbridge" : "Open the Drawbridge"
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
            let text = editor.textView.string, leavesOut = editor.cites.isOn && !FootnoteSettings.current.isCounted
            let length = WordCount(leavesOut ? Footnotes.removed(from: text) : text)
            count = "\(length.words.formatted()) word\(length.words == 1 ? "" : "s") · \(length.characters.formatted()) character\(length.characters == 1 ? "" : "s")"
        }
        let today = Day.today()
        let due = indexer?.index.taskItems().filter { !$0.isClosed && ($0.fields.due.map { $0 <= today } ?? false) }.count ?? 0
        layout.top.coffer.name = tabs.finder?.root.lastPathComponent ?? "Open a Coffer"
        showCitationCount()
        layout.bottom.show(hasFolder: tabs.finder != nil, count: count, due: due)
    }

    // MARK: Where the Drawbridge goes

    @objc func placeDrawbridge(_ sender: NSMenuItem) { drawbridge.move(to: DrawbridgePosition.allCases[sender.tag]) }

    func placeItem(_ item: NSMenuItem) -> Bool {
        item.state = drawbridge.position.tag == item.tag ? .on : .off
        return true
    }
}
