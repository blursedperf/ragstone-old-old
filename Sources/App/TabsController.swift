import AppKit

/// A pane: a bar of tabs, and the file in the chosen tab.
/// There is always at least one tab, which may be empty. Each shows something different.
final class TabsController: NSViewController {
    private(set) var tabs: [ContentController] = []
    private(set) var selected = 0
    let bar = TabBarView()
    let area = PagesView()
    /// Its tabs lie side by side.
    var isLooseleaf = false { didSet { if isLooseleaf != oldValue { update() } } }
    /// Tabs show above loose pages too.
    static let stripKey = "looseleafTabStrip"
    private var barHeight: NSLayoutConstraint!
    var finder: FileFinder?

    /// The chosen tab, or its file, is now a different one.
    var onChange: () -> Void = {}
    /// The button on an embedded PDF was clicked.
    var onOpenEmbed: (URL) -> Void = { _ in }
    /// A [[link]] was clicked.
    var onFollow: (NoteLink) -> Void = { _ in }
    /// The last file was closed. Returns true if that closed the pane too.
    var onEmpty: () -> Bool = { false }
    var onSplit: (Int, PaneTree.Side) -> Void = { _, _ in }
    var onClosed: (TabItem) -> Void = { _ in }
    /// Another tab with the same file, in another pane.
    var twin: (ContentController, URL) -> ContentController? = { _, _ in nil }

    weak var tabHost: TabHost? { didSet { for tab in tabs { tab.tabHost = tabHost } } }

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
        bar.onPick = { [weak self] in
            self?.selected = $0
            self?.update()
        }
        bar.onCursor = { [weak self] n in self?.area.spines.enumerated().forEach { $1.hasKeyboard = $0 == n } }
        bar.onClose = { [weak self] in self?.close($0) }
        bar.onMove = { [weak self] in self?.move($0, to: $1) }
        area.onSelect = { [weak self] in self?.select($0) }
        area.onClose = { [weak self] in self?.close($0) }
        area.onCarry = { [weak self] in self?.bar.onCarry($0, $1) }
        area.onRelease = { [weak self] in self?.bar.onRelease($0, $1) }
        area.makeMenu = { [weak self] in self?.menu(for: $0) }
        area.onShow = { [weak self] shown in
            // Pages from the last session are read once they can be seen.
            guard let self else { return }
            for n in shown where self.tabs.indices.contains(n) { self.tabs[n].wake() }
        }
        bar.makeMenu = { [weak self] in self?.menu(for: $0) }
        bar.onNew = { [weak self] in self?.newTab() }
        insert(ContentController(), at: 0)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        update()
    }

    private func insert(_ tab: ContentController, at index: Int) {
        addChild(tab)
        tab.view.frame = area.bounds
        tab.editor.finder = finder
        tab.editor.embeds.onOpen = { [weak self] in self?.onOpenEmbed($0) }
        tab.editor.onFollow = { [weak self] in self?.onFollow($0) }
        tab.twin = { [weak self, weak tab] url in tab.flatMap { self?.twin($0, url) } }
        tab.tabHost = tabHost
        if finder != nil, tab.item == nil { tab.close() } // Shows the hint about opening files.
        tabs.insert(tab, at: index)
    }

    /// Themes choose how high the tabs are.
    @objc private func themeChanged() { if !tabs.isEmpty { update(quietly: true) } }

    /// Shows the chosen tab and redraws the bar.
    func update(quietly: Bool = false) {
        current.wake()
        let labels = TabLabel.labels(for: tabs.map(\.item), root: finder?.root), isLoose = isLooseleaf && finder != nil
        area.show(tabs.map(\.view), labels, selected: selected, isLooseleaf: isLoose)
        bar.showsTabs = !isLoose || Session.defaults.bool(forKey: Self.stripKey)
        barHeight.constant = finder == nil ? 0 : TabBarView.height
        bar.isHidden = finder == nil
        bar.show(labels, selected: selected)
        if !quietly { onChange() }
    }

    // MARK: Opening and choosing

    /// Brings back the tabs of the last session, in place of the one empty tab.
    /// Only the chosen file is read now, so many tabs do not slow the launch.
    func restore(_ session: Session.Pane) {
        for item in session.items {
            let tab = tabs[0].item == nil ? tabs[0] : ContentController()
            if tab !== tabs[0] { insert(tab, at: tabs.count) }
            tab.openLater(item)
        }
        selected = tabs.firstIndex { $0.item == session.selected } ?? 0
        isLooseleaf = session.isLooseleaf
        update()
    }

    /// Starts again with one empty tab, for a new folder. Everything must have been saved.
    func reset(_ finder: FileFinder) {
        self.finder = finder
        for tab in tabs.dropFirst() { discard(tab) }
        tabs = [tabs[0]]
        selected = 0
        isLooseleaf = false
        tabs[0].editor.finder = finder
        tabs[0].close()
        update()
    }

    /// Goes to the tab that shows it, or opens it in a new one. An empty tab is used first.
    func open(_ item: TabItem) throws {
        if let index = tabs.firstIndex(where: { $0.item == item }) {
            selected = index
        } else if current.item == nil {
            try current.open(item)
        } else {
            let tab = ContentController()
            tab.loadViewIfNeeded()
            tab.editor.finder = finder
            tab.tabHost = tabHost
            tab.twin = { [weak self, weak tab] url in tab.flatMap { self?.twin($0, url) } }
            try tab.open(item)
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

    /// A page beside the chosen one was clicked, or has the keyboard.
    func use(_ index: Int?) {
        guard isLooseleaf, let index, index != selected, tabs.indices.contains(index) else { return }
        selected = index
        update()
    }

    /// Which page is at a point in the pane, whether by its spine or not.
    func page(at point: NSPoint) -> Int? { tabs.indices.last { !tabs[$0].view.isHidden && tabs[$0].view.convert(tabs[$0].view.bounds, to: view).contains(point) } }

    /// Goes to the tab `offset` places along, round the ends.
    func step(_ offset: Int) { select((selected + offset + tabs.count) % tabs.count) }

    func move(_ from: Int, to: Int) {
        guard from != to, tabs.indices.contains(from), tabs.indices.contains(to) else { return }
        let chosen = current
        tabs.insert(tabs.remove(at: from), at: to)
        selected = tabs.firstIndex { $0 === chosen } ?? 0
        update()
    }

    // MARK: To and from other panes

    /// Takes a tab out, still open. An empty one takes its place if it was the last.
    func take(_ index: Int) -> ContentController {
        if tabs.count == 1 { insert(ContentController(), at: 1) }
        let tab = tabs.remove(at: index)
        tab.view.removeFromSuperview()
        tab.removeFromParent()
        if index <= selected { selected = max(0, selected - 1) }
        update()
        return tab
    }

    /// Adds a tab from another pane and chooses it. If what it shows is open here already, that tab is chosen.
    func put(_ tab: ContentController, at index: Int) {
        if let item = tab.item, let own = tabs.firstIndex(where: { $0.item == item }) {
            tab.close()
            selected = own
        } else {
            let isUnused = tabs.count == 1 && current.item == nil
            insert(tab, at: min(index, tabs.count))
            selected = tabs.firstIndex { $0 === tab } ?? 0
            if isUnused {
                discard(tabs.remove(at: 1 - selected))
                selected = 0
            }
        }
        update()
    }

    // MARK: Closing

    /// Returns false if the user chose to keep a tab whose changes could not be saved.
    @discardableResult
    func close(_ index: Int) -> Bool {
        let tab = tabs[index]
        if !tab.isShared { tab.editor.tidyOnLeaving() }
        guard tab.save() || tab.isShared || SaveAlerts.discard(tab.file, title: "Close without saving?", button: "Close Without Saving") else { return false }
        if let item = tab.item { onClosed(item) }
        remove([tab])
        return true
    }

    /// Closes every tab, and the pane with them if there are others.
    func closeAll() {
        for tab in tabs where tab.item != nil {
            guard let i = tabs.firstIndex(where: { $0 === tab }), close(i) else { return }
        }
        if tabs.count == 1, current.item == nil { _ = onEmpty() }
    }

    func closeOthers(_ index: Int) {
        let keep = tabs[index]
        for tab in tabs where tab !== keep {
            guard let i = tabs.firstIndex(where: { $0 === tab }), close(i) else { break }
        }
    }

    /// Takes tabs away. The last one is emptied instead.
    func remove(_ gone: [ContentController]) {
        guard !gone.isEmpty else { return }
        let hadFocus = (view.window?.firstResponder as? NSView)?.isDescendant(of: current.view) == true
        for tab in gone {
            guard tabs.count > 1, let index = tabs.firstIndex(where: { $0 === tab }) else { tab.close(); continue }
            tabs.remove(at: index)
            // Go left, which is usually the file this one was opened from.
            if index <= selected { selected = max(0, selected - 1) }
            discard(tab)
        }
        update()
        if gone.contains(where: { $0 === current }), onEmpty() { return }
        if hadFocus { current.focus() }
    }

    /// Forgets every tab, for a pane that is going. Everything must have been saved.
    func discardAll() {
        for tab in tabs { discard(tab) }
    }

    private func discard(_ tab: ContentController) {
        tab.close()
        tab.view.removeFromSuperview()
        tab.removeFromParent()
    }
}
