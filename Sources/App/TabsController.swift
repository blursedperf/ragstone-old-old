import AppKit

/// The right side of the window: a bar of tabs, and the file in the chosen tab.
/// There is always at least one tab, which may be empty. A file is open in one tab at most.
final class TabsController: NSViewController {
    private(set) var tabs: [ContentController] = []
    private(set) var selected = 0
    private let bar = TabBarView()
    private let area = NSView()
    private var barHeight: NSLayoutConstraint!
    private var resolver: EmbedResolver?

    /// The chosen tab, or its file, is now a different one.
    var onChange: () -> Void = {}
    /// The button on an embedded PDF was clicked.
    var onOpenEmbed: (URL) -> Void = { _ in }

    var current: ContentController { tabs[selected] }

    // MARK: View

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 760, height: 640))
        for v in [area, bar] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        barHeight = bar.heightAnchor.constraint(equalToConstant: 0)
        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            barHeight,
            bar.topAnchor.constraint(equalTo: guide.topAnchor),
            bar.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            area.topAnchor.constraint(equalTo: bar.bottomAnchor),
            area.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            area.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            area.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        bar.onSelect = { [weak self] in self?.select($0) }
        bar.onClose = { [weak self] in self?.close($0) }
        bar.onCloseOthers = { [weak self] in self?.closeOthers($0) }
        bar.onMove = { [weak self] in self?.move($0, to: $1) }
        bar.onNew = { [weak self] in self?.newTab() }
        insert(ContentController(), at: 0)
        update()
    }

    private func insert(_ tab: ContentController, at index: Int) {
        addChild(tab)
        tab.view.frame = area.bounds
        tab.view.autoresizingMask = [.width, .height]
        tab.view.isHidden = true
        area.addSubview(tab.view)
        tab.editor.resolver = resolver
        tab.editor.embeds.onOpen = { [weak self] in self?.onOpenEmbed($0) }
        if resolver != nil, tab.file == nil { tab.close() } // Shows the hint about opening files.
        tabs.insert(tab, at: index)
    }

    /// Shows the chosen tab and redraws the bar.
    private func update() {
        for (i, tab) in tabs.enumerated() { tab.view.isHidden = i != selected }
        barHeight.constant = resolver == nil ? 0 : TabBarView.height
        bar.isHidden = resolver == nil
        bar.show(TabLabel.labels(for: tabs.map(\.file), root: resolver?.root), selected: selected)
        onChange()
    }

    // MARK: Opening and choosing

    /// Starts again with one empty tab, for a new folder. Everything must have been saved.
    func reset(_ resolver: EmbedResolver) {
        self.resolver = resolver
        for tab in tabs.dropFirst() { discard(tab) }
        tabs = [tabs[0]]
        selected = 0
        tabs[0].editor.resolver = resolver
        tabs[0].close()
        update()
    }

    /// Opens a file in this tab or a new one, or goes to the tab that already has it.
    /// Returns false if the file in this tab could not be saved to make way.
    func open(_ url: URL, inNewTab: Bool) throws -> Bool {
        if let index = tabs.firstIndex(where: { $0.file == url }) {
            selected = index
        } else if inNewTab, current.file != nil {
            let tab = ContentController()
            tab.loadViewIfNeeded()
            tab.editor.resolver = resolver
            try tab.open(url)
            insert(tab, at: selected + 1)
            selected += 1
        } else {
            guard current.save() else { return false }
            try current.open(url)
        }
        update()
        return true
    }

    func newTab() {
        insert(ContentController(), at: selected + 1)
        selected += 1
        update()
    }

    func select(_ index: Int) {
        guard tabs.indices.contains(index) else { return }
        if index != selected {
            selected = index
            update()
        }
        current.focus()
    }

    /// Goes to the tab `offset` places along, round the ends.
    func step(_ offset: Int) { select((selected + offset + tabs.count) % tabs.count) }

    func move(_ from: Int, to: Int) {
        guard from != to, tabs.indices.contains(from), tabs.indices.contains(to) else { return }
        let chosen = current
        tabs.insert(tabs.remove(at: from), at: to)
        selected = tabs.firstIndex { $0 === chosen } ?? 0
        update()
    }

    // MARK: Closing

    /// Returns false if the user chose to keep a tab whose changes could not be saved.
    @discardableResult
    func close(_ index: Int) -> Bool {
        let tab = tabs[index]
        guard tab.save() || SaveAlerts.discard(tab.file, title: "Close without saving?", button: "Close Without Saving") else { return false }
        remove([tab])
        return true
    }

    private func closeOthers(_ index: Int) {
        let keep = tabs[index]
        for tab in tabs where tab !== keep {
            guard let i = tabs.firstIndex(where: { $0 === tab }), close(i) else { break }
        }
    }

    /// Takes tabs away. The last one is emptied instead.
    private func remove(_ gone: [ContentController]) {
        let hadFocus = (view.window?.firstResponder as? NSView)?.isDescendant(of: current.view) == true
        for tab in gone {
            guard tabs.count > 1, let index = tabs.firstIndex(where: { $0 === tab }) else { tab.close(); continue }
            tabs.remove(at: index)
            if index < selected || selected == tabs.count { selected -= 1 }
            discard(tab)
        }
        update()
        if hadFocus { current.focus() }
    }

    private func discard(_ tab: ContentController) {
        tab.close()
        tab.view.removeFromSuperview()
        tab.removeFromParent()
    }

    // MARK: Files

    /// Saves every tab. Returns false, and shows the first tab that is still unsaved, if any fail.
    func saveAll() -> Bool {
        let failed = tabs.filter { !$0.save() }
        guard let first = failed.first, let index = tabs.firstIndex(where: { $0 === first }) else { return true }
        selected = index
        update()
        return false
    }

    func moved(_ old: URL, to new: URL) {
        for tab in tabs {
            if let file = tab.file, let now = SidebarController.path(file, movedFrom: old, to: new) { tab.moved(to: now) }
        }
        update()
    }

    func trashed(_ url: URL) {
        remove(tabs.filter { $0.file.flatMap { SidebarController.path($0, movedFrom: url, to: url) } != nil })
    }

    /// Tabs whose file has gone are closed. Unsaved changes are never dropped here.
    func diskChanged() {
        let open = tabs.filter { $0.file != nil }
        for tab in open { tab.diskChanged() }
        remove(open.filter { $0.file == nil })
    }
}
