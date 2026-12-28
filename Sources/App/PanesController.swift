import AppKit

/// The middle of the window: one pane, or several side by side and above each other. One of them is in
/// use, which is the one commands are about. See `PaneTree` for how they are laid out.
final class PanesController: NSViewController {
    var tree = PaneTree.pane(1)
    private(set) var panes: [Int: TabsController] = [:]
    /// The pane in use.
    private(set) var active = 1
    /// The ones used before it, latest last.
    private var recent: [Int] = []
    private var nextID = 2
    /// Only the pane in use shows, for now.
    var isZoomed = false
    private(set) var finder: FileFinder?
    /// What was closed since the folder was chosen, latest last.
    private var closed: [TabItem] = []
    var dividers: [DividerView] = []
    let dropMark = DropMark()
    private var watching: [Any] = []

    /// The pane in use, its chosen tab or that tab's file is now a different one, or the layout changed.
    var onChange: () -> Void = {}
    var onOpenEmbed: (URL) -> Void = { _ in }
    weak var plannerHost: PlannerHost? { didSet { for pane in panes.values { pane.plannerHost = plannerHost } } }
    var onFollow: (NoteLink) -> Void = { _ in }

    var current: TabsController { panes[active]! }
    var inOrder: [TabsController] { tree.ids.compactMap { panes[$0] } }
    var allTabs: [ContentController] { inOrder.flatMap(\.tabs) }

    override func loadView() {
        let root = PanesView(frame: NSRect(x: 0, y: 0, width: 760, height: 640))
        root.onLayout = { [weak self] in self?.arrange() }
        view = root
        add(1)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
    }

    @objc private func themeChanged() { for divider in dividers { divider.needsDisplay = true } }

    // MARK: Panes

    private func add(_ id: Int) {
        let pane = TabsController()
        panes[id] = pane
        pane.finder = finder
        pane.plannerHost = plannerHost
        addChild(pane)
        // Below the lines between panes, which reach a little over them to be easier to catch.
        view.addSubview(pane.view, positioned: .below, relativeTo: view.subviews.first)
        pane.onChange = { [weak self] in self?.onChange() }
        pane.onOpenEmbed = { [weak self] in self?.onOpenEmbed($0) }
        pane.onFollow = { [weak self] in self?.onFollow($0) }
        pane.onEmpty = { [weak self] in self?.remove(id) ?? false }
        pane.onClosed = { [weak self] in self?.closed.append($0) }
        // One that has not been read yet has nothing to share.
        pane.twin = { [weak self] tab, url in self?.allTabs.first { $0 !== tab && ($0.editor.note == url || $0.pdf.url == url) } }
        pane.onSplit = { [weak self, weak pane] index, side in
            pane?.select(index)
            self?.use(id)
            self?.split(side)
        }
        pane.bar.onCarry = { [weak self] in self?.carry(from: id, $0, to: $1) }
        pane.bar.onRelease = { [weak self] in self?.release(from: id, $0, at: $1) }
    }

    /// Adds an empty pane, placed by `place`, which is given its number.
    func makePane(_ place: (Int) -> PaneTree) -> Int {
        let id = nextID
        nextID += 1
        tree = place(id)
        add(id)
        return id
    }

    /// Takes away a pane whose files are closed or moved. Returns false if it is the only one.
    @discardableResult
    func remove(_ id: Int) -> Bool {
        guard let pane = panes[id], let rest = tree.removing(id) else { return false }
        let beside = [PaneTree.Side.left, .up, .right, .down].lazy.compactMap { self.tree.neighbour(of: id, $0) }.first
        tree = rest
        panes[id] = nil
        recent.removeAll { $0 == id }
        pane.discardAll()
        pane.view.removeFromSuperview()
        pane.removeFromParent()
        let wasInUse = active == id
        if wasInUse {
            active = recent.popLast() ?? beside ?? tree.ids[0]
            isZoomed = false
        }
        changed()
        if wasInUse { takeKeyboard() }
        return true
    }

    func number(of pane: TabsController) -> Int? { panes.first { $0.value === pane }?.key }

    /// Makes a pane the one in use, without moving the keyboard.
    func use(_ id: Int) {
        guard id != active, panes[id] != nil else { return }
        recent.removeAll { $0 == id || $0 == active }
        recent.append(active)
        active = id
        changed()
    }

    /// After a change to the panes or the one in use.
    func changed() {
        if panes.count == 1 { isZoomed = false }
        for (id, pane) in panes { (pane.bar.isInUse, pane.area.isInUse) = (id == active, id == active) }
        arrange()
        onChange()
    }

    /// Gives the pane in use the keyboard, unless something outside the panes has it.
    private func takeKeyboard() {
        if let holder = view.window?.firstResponder as? NSView, !holder.isDescendant(of: view) { return }
        current.current.focus()
    }

    // MARK: Following the keyboard and the mouse

    /// The pane in use is the last one that was clicked or had the keyboard.
    func follow(_ window: NSWindow) {
        watching = [window.observe(\.firstResponder) { [weak self] window, _ in
            guard let self, let holder = window.firstResponder as? NSView else { return }
            guard let (id, pane) = self.panes.first(where: { holder.isDescendant(of: $0.value.view) }) else { return }
            self.use(id)
            // Once whatever moved the keyboard is done, unless it went on to open something.
            let chosen = pane.current
            DispatchQueue.main.async { [weak pane, weak holder, weak chosen] in
                guard let pane, let holder, window.firstResponder === holder, pane.current === chosen else { return }
                pane.use(pane.tabs.firstIndex { holder.isDescendant(of: $0.view) })
            }
        }]
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] event in
            if let self, event.window === self.view.window { self.pressed(at: self.view.convert(event.locationInWindow, from: nil)) }
            return event
        }) { watching.append(monitor) }
    }

    /// For places that do not take the keyboard themselves, such as an empty pane.
    func pressed(at point: NSPoint) {
        guard !dividers.contains(where: { !$0.isHidden && $0.frame.contains(point) }),
              let (id, pane) = panes.first(where: { !$0.value.view.isHidden && $0.value.view.frame.contains(point) }) else { return }
        use(id)
        let page = pane.page(at: pane.view.convert(point, from: view)), chosen = pane.current
        DispatchQueue.main.async { [weak self, weak pane, weak chosen] in
            if pane?.current === chosen { pane?.use(page) }
            guard let self, let pane, self.active == id, (self.view.window?.firstResponder as? NSView)?.isDescendant(of: pane.view) != true else { return }
            pane.current.focus()
        }
    }

    // MARK: Opening

    /// Goes to the tab that shows it, in any pane, or opens it in a new one in the pane in use.
    func open(_ item: TabItem) throws {
        if !current.tabs.contains(where: { $0.item == item }), let tab = allTabs.first(where: { $0.item == item }) { return show(tab) }
        try current.open(item)
    }

    /// Chooses a tab and uses its pane.
    func show(_ tab: ContentController) {
        for (id, pane) in panes {
            guard let index = pane.tabs.firstIndex(where: { $0 === tab }) else { continue }
            use(id)
            pane.select(index)
        }
    }

    /// What was closed last, if it is still there and is not open.
    func takeClosed() -> TabItem? {
        while let item = closed.popLast() {
            if item.file.map({ Fingerprint($0) != nil }) ?? true, !allTabs.contains(where: { $0.item == item }) { return item }
        }
        return nil
    }

    var hasClosed: Bool { !closed.isEmpty }

    // MARK: Folder and session

    /// Starts again with one empty pane, for a new folder. Everything must have been saved.
    func reset(_ finder: FileFinder) {
        self.finder = finder
        start(.pane(active), using: active)
        closed = []
        current.reset(finder)
    }

    /// Leaves only panes that are in `new`, and adds the ones that are missing.
    private func start(_ new: PaneTree, using id: Int) {
        for (old, pane) in panes where !new.ids.contains(old) {
            pane.discardAll()
            pane.view.removeFromSuperview()
            pane.removeFromParent()
            panes[old] = nil
        }
        tree = new
        for id in new.ids where panes[id] == nil { add(id) }
        nextID = (new.ids.max() ?? 0) + 1
        (active, recent, isZoomed) = (id, [], false)
        changed()
    }

    var session: Session {
        Session(tree: tree, panes: panes.mapValues { Session.Pane(items: $0.tabs.compactMap(\.item), selected: $0.current.item, isLooseleaf: $0.isLooseleaf) }, active: active)
    }

    /// Brings back the panes and tabs of the last session, in place of the one empty tab.
    func restore(_ session: Session) {
        start(session.tree, using: session.active)
        for (id, pane) in session.panes { panes[id]?.restore(pane) }
    }

    // MARK: Files

    /// Saves every tab. Returns false, and shows the first tab that is still unsaved, if any fail.
    func saveAll() -> Bool {
        var tried = Set<URL>()
        let failed = allTabs.filter { tab in
            guard let file = tab.file, tried.insert(file).inserted else { return false }
            return !tab.save()
        }
        guard let first = failed.first else { return true }
        show(first)
        return false
    }

    func moved(_ old: URL, to new: URL) {
        for tab in allTabs {
            if let file = tab.file, let now = FileMove.path(file, movedFrom: old, to: new) { tab.moved(to: now) }
        }
        closed = closed.map { item in item.file.flatMap { FileMove.path($0, movedFrom: old, to: new) }.map(TabItem.file) ?? item }
        for pane in inOrder { pane.update() }
    }

    func trashed(_ url: URL) {
        for pane in inOrder { pane.remove(pane.tabs.filter { $0.file.flatMap { FileMove.path($0, movedFrom: url, to: url) } != nil }) }
    }

    /// Tabs whose file has gone are closed. Unsaved changes are never dropped here.
    func diskChanged() {
        let open = allTabs.filter { $0.file != nil }
        for tab in open { tab.diskChanged() }
        let gone = open.filter { $0.file == nil }
        for pane in inOrder { pane.remove(pane.tabs.filter { tab in gone.contains { $0 === tab } }) }
    }
}

/// Holds the panes. Measured from the top left, as `PaneTree` is.
final class PanesView: NSView {
    var onLayout: () -> Void = {}
    override var isFlipped: Bool { true }
    override func layout() {
        super.layout()
        onLayout()
    }
}
