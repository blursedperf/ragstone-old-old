import AppKit

/// A database in a tab: a bar of choices, and a table of the notes it finds. Each change is saved at once.
final class DatabaseController: NSViewController, NSMenuItemValidation {
    var url: URL
    weak var host: DatabaseHost?
    private(set) var database = Database()
    /// The view that shows, of those in the file.
    private(set) var chosen = 0
    private(set) var result: DatabaseResult?
    /// The groups that are folded away, by their keys.
    private(set) var folded: Set<String> = []
    /// Changes to the notes and to the database itself, made here.
    let undo = UndoManager()

    private(set) lazy var bar = DatabaseBar(self)
    private(set) lazy var grid = GridView(self)
    /// The drop-down that is open.
    var panel: DatabasePanel?
    /// The file as it was last read or written.
    private var known = Data()
    /// Why the file can't be read now, though it could before.
    private var trouble: String?
    private var rows: [DataRow] = []
    private var kinds: PropertyKinds?
    private var usual: [String: PropertyKind?] = [:]
    private var isStale = true
    private var fitted: CGFloat = 0
    /// A note just made here, which gets the keyboard once it shows.
    private var newest: String?

    var current: DatabaseView { database.views[chosen] }
    var stop: NSView { grid }
    var hasKeyboard: Bool { (view.window?.firstResponder as? NSView)?.isDescendant(of: view) == true }
    override var undoManager: UndoManager? { undo }

    init(_ url: URL) {
        self.url = url
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let root = PlannerView(frame: NSRect(x: 0, y: 0, width: 760, height: 640))
        root.onKey = { [weak self] in self?.handle($0) ?? false }
        root.onLayout = { [weak self] in self?.layOut() }
        root.onShow = { [weak self] in self?.refresh() }
        root.addSubview(grid.scroll)
        root.addSubview(bar)
        view = root
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
    }

    @objc private func themeChanged() {
        closePanel()
        bar.needsDisplay = true
        view.needsDisplay = true
        arrange()
    }

    // MARK: The file

    func read() throws {
        let data = try NoteIO.readData(url)
        database = try Self.database(data)
        (known, trouble) = (data, nil)
        chosen = min(chosen, database.views.count - 1)
    }

    private static func database(_ data: Data) throws -> Database {
        guard let text = String(data: data, encoding: .utf8) else { throw NoteError.notText }
        return try Database(text)
    }

    /// Returns false if the file has gone.
    func diskChanged() -> Bool {
        guard Fingerprint(url) != nil else { return false }
        guard (try? NoteIO.readData(url)) != known else { return true }
        do { try read() } catch { trouble = "The file can't be read as it is now. \(error.localizedDescription)" }
        refresh(evenIfSame: true)
        return true
    }

    /// Makes a change and saves it, keeping whatever another app has changed in the file since.
    func change(_ work: (inout Database) -> Void) {
        do {
            if try NoteIO.readData(url) != known { try read() }
            let old = database
            var new = old
            work(&new)
            guard new != old else { return refresh(evenIfSame: true) }
            let data = Data(new.text.utf8)
            try NoteIO.write(data, to: url)
            (database, known, trouble) = (new, data, nil)
            chosen = min(chosen, new.views.count - 1)
            undo.registerUndo(withTarget: self) { $0.change { $0 = old } }
        } catch { host?.report(error, url.lastPathComponent) }
        refresh(evenIfSame: true)
        host?.databaseChanged(url)
    }

    func changeView(_ work: (inout DatabaseView) -> Void) {
        let n = chosen
        change { if $0.views.indices.contains(n) { work(&$0.views[n]) } }
    }

    func choose(view n: Int) {
        guard database.views.indices.contains(n) else { return }
        closePanel()
        (chosen, folded) = (n, [])
        refresh(evenIfSame: true)
    }

    func close() {
        finishTyping()
        closePanel()
    }

    // MARK: What is shown

    func refresh(evenIfSame: Bool = false) {
        guard isViewLoaded, !view.isHiddenOrHasHiddenAncestor, grid.typing == nil, grid.sizing == nil, let host else { return isStale = true }
        let now = host.dataRows, isNew = now != rows
        guard isNew || evenIfSame || isStale else { return }
        isStale = false
        if isNew || kinds == nil { (rows, kinds, usual) = (now, PropertyKinds(host.finder), [:]) }
        result = DatabaseResult(database, current, rows)
        arrange()
        bar.show()
        panel?.refresh()
        if let path = newest, let line = grid.grid?.line(of: path) {
            newest = nil
            startFilling(line)
        }
    }

    func typingEnded() { if isStale { refresh() } }

    /// Lays the table out again, as it is now.
    func arrange() {
        guard let result else { return }
        fitted = grid.scroll.contentSize.width
        grid.show(GridLayout(database, current, result, folded: folded, room: fitted, dragging: grid.sizing, .current))
    }

    private func layOut() {
        let size = view.bounds.size, top = bar.height
        bar.frame = NSRect(x: 0, y: 0, width: size.width, height: top)
        grid.scroll.frame = NSRect(x: 0, y: top, width: size.width, height: max(0, size.height - top))
        if grid.scroll.contentSize.width != fitted { arrange() } else { grid.fit() }
        placePanel()
    }

    func fold(_ key: String) {
        if folded.remove(key) == nil { folded.insert(key) }
        arrange()
    }

    /// What is wrong, for the line under the bar.
    var problem: String? { trouble ?? result?.problem }

    func say(_ text: String) { bar.say(text) }

    // MARK: Properties

    /// Every property there is to show: the table's, the notes', the formulas and what every file has.
    var properties: [String] {
        let all = (result?.columns ?? []) + (kinds?.names ?? []).map { "note." + $0 } + database.formulas.keys.sorted().map { "formula." + $0 } + Database.fileNames.map(\.0)
        return all.reduce(into: (list: [String](), seen: Set<String>())) { if $0.seen.insert($1).inserted { $0.list.append($1) } }.list
    }

    func values(of name: String) -> [String] { DataRow.values(of: name, in: rows).map(\.value.text) }

    /// What a note's own property usually holds.
    func usualKind(_ name: String) -> PropertyKind? {
        if let known = usual[name] { return known }
        let kind = kinds?.usual(name)
        usual[name] = .some(kind)
        return kind
    }

    /// How a value in a cell is typed.
    func kind(_ id: String, _ row: DataRow) -> PropertyKind {
        guard let name = Database.own(id) else { return .text }
        let value = (row.properties[name] ?? .none).property
        return value == .empty ? usualKind(name) ?? PropertyKind.guess(name) : PropertyKind(value)
    }

    /// Which tests a filter can have.
    func testKind(_ id: String) -> DatabaseTest.Kind {
        if let kind = DatabaseTest.fileKind(id) { return kind }
        return switch Database.own(id).flatMap(usualKind) { case .number: .number; case .date: .date; case .list: .list; case .checkbox: .checkbox; default: .text }
    }

    func name(of group: DatabaseResult.Group) -> String {
        guard !group.value.isEmpty else { return "No value" }
        let id = current.group?.property ?? ""
        if case .flag(let on) = group.value { return on ? "Ticked" : "Not ticked" }
        return GridCell.shown(group.value, id).text
    }

    // MARK: New notes

    /// Asks for a note that these filters would show, with an empty property for each column.
    @objc func newNote() {
        finishTyping()
        closePanel()
        let tests = ([database.filters, current.filters].compactMap { $0 }).flatMap(\.needed).map { DatabaseTest($0, kind: testKind) }
        var (folder, properties) = DatabaseTest.start(tests, today: .today())
        for id in result?.columns ?? [] {
            if let name = Database.own(id), !properties.contains(where: { $0.name == name }) { properties.append(Property(name: name, value: usualKind(name) == .list ? .list([]) : .empty)) }
        }
        let beside = host?.finder?.relativePath(url).map(FolderMap.folder) ?? ""
        host?.addNote(in: folder ?? beside, "New note in “\(url.deletingPathExtension().lastPathComponent)”", with: properties) { [weak self] path in
            guard let self else { return }
            self.newest = path
            self.refresh(evenIfSame: true)
            guard self.newest != nil else { return }
            self.newest = nil
            self.say("“\((FolderMap.name(path) as NSString).deletingPathExtension)” was made, but is not one of the notes shown here")
        }
    }

    /// Goes to the first value a new note still needs.
    private func startFilling(_ line: Int) {
        guard let grid = grid.grid, let row = grid.row(line) else { return }
        let empty = grid.columns.indices.first { Database.own(grid.columns[$0]) != nil && grid.value(row, grid.columns[$0]).isEmpty && kind(grid.columns[$0], row) != .checkbox }
        view.window?.makeFirstResponder(self.grid)
        self.grid.go(to: .init(line: line, column: empty ?? 0))
        if empty != nil { self.grid.edit(self.grid.place) }
    }
}
