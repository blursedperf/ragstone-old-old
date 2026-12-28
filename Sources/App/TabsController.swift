import AppKit

/// The middle of the window: a bar of tabs, and the file in the chosen tab.
/// There is always at least one tab, which may be empty. A file is open in one tab at most.
final class TabsController: NSViewController {
    private(set) var tabs: [ContentController] = []
    private(set) var selected = 0
    private let bar = TabBarView()
    private let area = NSView()
    private var barHeight: NSLayoutConstraint!
    private(set) var finder: FileFinder?

    /// The chosen tab, or its file, is now a different one.
    var onChange: () -> Void = {}
    /// The button on an embedded PDF was clicked.
    var onOpenEmbed: (URL) -> Void = { _ in }
    /// A [[link]] was clicked.
    var onFollow: (NoteLink) -> Void = { _ in }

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
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        update()
    }

    private func insert(_ tab: ContentController, at index: Int) {
        addChild(tab)
        tab.view.frame = area.bounds
        tab.view.autoresizingMask = [.width, .height]
        tab.view.isHidden = true
        area.addSubview(tab.view)
        tab.editor.finder = finder
        tab.editor.embeds.onOpen = { [weak self] in self?.onOpenEmbed($0) }
        tab.editor.onFollow = { [weak self] in self?.onFollow($0) }
        if finder != nil, tab.file == nil { tab.close() } // Shows the hint about opening files.
        tabs.insert(tab, at: index)
    }

    /// Themes choose how high the tabs are.
    @objc private func themeChanged() { barHeight.constant = finder == nil ? 0 : TabBarView.height }

    /// Shows the chosen tab and redraws the bar.
    private func update() {
        current.wake()
        for (i, tab) in tabs.enumerated() { tab.view.isHidden = i != selected }
        barHeight.constant = finder == nil ? 0 : TabBarView.height
        bar.isHidden = finder == nil
        bar.show(TabLabel.labels(for: tabs.map(\.file), root: finder?.root), selected: selected)
        onChange()
    }

    // MARK: Opening and choosing

    var session: Session { Session(files: tabs.compactMap(\.file), selected: current.file) }

    /// Brings back the tabs of the last session, in place of the one empty tab.
    /// Only the chosen file is read now, so many tabs do not slow the launch.
    func restore(_ session: Session) {
        for file in session.files {
            let tab = tabs[0].file == nil ? tabs[0] : ContentController()
            if tab !== tabs[0] { insert(tab, at: tabs.count) }
            tab.openLater(file)
        }
        selected = tabs.firstIndex { $0.file == session.selected } ?? 0
        update()
    }

    /// Starts again with one empty tab, for a new folder. Everything must have been saved.
    func reset(_ finder: FileFinder) {
        self.finder = finder
        for tab in tabs.dropFirst() { discard(tab) }
        tabs = [tabs[0]]
        selected = 0
        tabs[0].editor.finder = finder
        tabs[0].close()
        update()
    }

    /// Goes to the tab that has the file, or opens it in a new one. An empty tab is used first.
    func open(_ url: URL) throws {
        if let index = tabs.firstIndex(where: { $0.file == url }) {
            selected = index
        } else if current.file == nil {
            try current.open(url)
        } else {
            let tab = ContentController()
            tab.loadViewIfNeeded()
            tab.editor.finder = finder
            try tab.open(url)
            insert(tab, at: selected + 1)
            selected += 1
        }
        update()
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
            // Go left, which is usually the file this one was opened from.
            if index <= selected { selected = max(0, selected - 1) }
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
            if let file = tab.file, let now = FileMove.path(file, movedFrom: old, to: new) { tab.moved(to: now) }
        }
        update()
    }

    func trashed(_ url: URL) {
        remove(tabs.filter { $0.file.flatMap { FileMove.path($0, movedFrom: url, to: url) } != nil })
    }

    /// Tabs whose file has gone are closed. Unsaved changes are never dropped here.
    func diskChanged() {
        let open = tabs.filter { $0.file != nil }
        for tab in open { tab.diskChanged() }
        remove(open.filter { $0.file == nil })
    }
}
