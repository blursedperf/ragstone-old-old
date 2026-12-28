import AppKit

/// Switching between Coffers, and making them.
extension MainWindowController {
    @objc func chooseFolder(_ sender: Any?) {
        guard panes.saveAll(), let window else { return }
        FolderAccess.choose(in: window) { [weak self] in self?.use($0, restoringTabs: true) }
    }

    @objc func newCoffer(_ sender: Any?) {
        guard panes.saveAll(), let window else { return }
        FolderAccess.make(in: window) { [weak self] result in
            switch result {
            case .success(let url): self?.use(url)
            case .failure(let error): Dialog.tell("The Coffer could not be made", error.localizedDescription, over: self?.window)
            }
        }
    }

    /// The list of them, in the Drawbridge.
    @objc func switchCoffer(_ sender: Any?) {
        guard let window else { return }
        guard tabs.finder != nil else { return chooseFolder(sender) }
        drawbridge.open(over: window)
        drawbridge.show(.coffer)
        drawbridge.open(.coffers)
    }

    /// Its tabs come back as they were left.
    func openCoffer(at place: String) {
        guard let coffer = Coffers.all.first(where: { $0.place == place }), panes.saveAll() else { return }
        guard let url = FolderAccess.open(coffer) else {
            return Dialog.tell("“\(coffer.name)” could not be opened", "It was at \(place). It may have been moved or deleted, or be on a disk that is not connected.", over: window)
        }
        use(url, restoringTabs: true)
    }

    // MARK: The menu under its name

    @objc func showCofferMenu(_ sender: NSButton) {
        let menu = NSMenu(), all = Coffers.all, here = tabs.finder.map { FolderAccess.place(of: $0.root) }
        func add(_ title: String, _ symbol: String, _ action: Selector) -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            return item
        }
        if !all.isEmpty { menu.addItem(.sectionHeader(title: "Coffers")) }
        for coffer in all {
            // Where it is tells apart two with the same name.
            let isOnly = all.filter { $0.name == coffer.name }.count == 1
            let item = add(isOnly ? coffer.name : "\(coffer.name) — \(FolderMap.folder(coffer.place))", "house", #selector(cofferChosen(_:)))
            item.representedObject = coffer.place
            item.state = coffer.place == here ? .on : .off
        }
        if !all.isEmpty { menu.addItem(.separator()) }
        _ = add("New Coffer…", "plus", #selector(newCoffer(_:)))
        _ = add("Open Folder as Coffer…", "folder", #selector(chooseFolder(_:)))
        if here != nil {
            menu.addItem(.separator())
            _ = add("Show in Finder", "arrow.up.forward.app", #selector(showFolderInFinder))
        }
        OpenMenu.show(menu, under: sender)
    }

    @objc private func cofferChosen(_ item: NSMenuItem) {
        guard let place = item.representedObject as? String, item.state != .on else { return }
        openCoffer(at: place)
    }

    @objc private func showFolderInFinder() {
        if let root = tabs.finder?.root { NSWorkspace.shared.activateFileViewerSelecting([root]) }
    }
}
