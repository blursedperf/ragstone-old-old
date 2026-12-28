import AppKit

/// What the table and the bar change.
extension DatabaseController {
    func finishTyping() { grid.finishTyping(saving: true) }

    /// Writes a value to a note, where it can be undone.
    func set(_ path: String, _ name: String, _ value: Property.Value?) {
        do {
            let was = try host?.setProperty(name, of: path, to: value)
            guard was != value else { return }
            undo.registerUndo(withTarget: self) { $0.set(path, name, was) }
        } catch { host?.report(error, path) }
    }

    @objc func undo(_ sender: Any?) { undo.undo() }
    @objc func redo(_ sender: Any?) { undo.redo() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)): undo.canUndo
        case #selector(redo(_:)): undo.canRedo
        default: true
        }
    }

    // MARK: Columns

    func sort(by id: String, adding: Bool = false) { changeView { $0.sort(by: id, adding: adding) } }
    func setWidth(_ id: String, _ width: CGFloat?) { changeView { $0.setWidth(id, width.map { Double($0) }) } }

    func move(_ id: String, before other: String?) {
        let shown = result?.columns ?? []
        changeView { $0.move(id, before: other, in: shown) }
    }

    func setShown(_ id: String, _ isShown: Bool) {
        let shown = result?.columns ?? []
        guard isShown || shown.count > 1 else { return NSSound.beep() }
        changeView { $0.columns = isShown ? shown + [id] : shown.filter { $0 != id } }
    }

    func group(by id: String?) {
        changeView { $0.group = id.map { .init(property: $0) } }
    }

    private func addFilter(_ id: String, _ way: String, _ value: String) {
        guard let text = DatabaseTest(property: id, way: way, value: value).expression(testKind(id)) else { return NSSound.beep() }
        changeView { $0.tests = ($0.tests.list + [.test(text)], $0.tests.isAny && !$0.tests.list.isEmpty) }
    }

    // MARK: Menus

    private func add(_ menu: NSMenu, _ title: String, isOn: Bool = false, _ work: @escaping () -> Void) { menu.addItem(WorkItem(title, isOn: isOn, work)) }

    private func addMenu(_ menu: NSMenu, _ title: String, _ inside: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = inside
        menu.addItem(item)
    }

    func headingMenu(_ id: String) -> NSMenu {
        let menu = NSMenu(), columns = result?.columns ?? [], n = columns.firstIndex(of: id) ?? 0, words = SortWords(testKind(id))
        let sort = current.sorts.first { $0.property == id }
        add(menu, "Sort \(words.up)", isOn: sort?.isDown == false) { [weak self] in self?.changeView { $0.sorts = [.init(property: id)] } }
        add(menu, "Sort \(words.down)", isOn: sort?.isDown == true) { [weak self] in self?.changeView { $0.sorts = [.init(property: id, isDown: true)] } }
        if sort != nil { add(menu, "Don't sort by this") { [weak self] in self?.changeView { $0.sorts.removeAll { $0.property == id } } } }
        menu.addItem(.separator())
        let isGroup = current.group?.property == id
        add(menu, isGroup ? "Don't group by this" : "Group by this") { [weak self] in self?.group(by: isGroup ? nil : id) }
        if let name = Database.own(id) {
            let list = NSMenu(), kind = testKind(id)
            if [.text, .list, .number].contains(kind) {
                for value in values(of: name).prefix(25) {
                    add(list, GridCell.shown(.text(value), "").text) { [weak self] in self?.addFilter(id, kind == .list ? "has" : kind == .number ? "eq" : "is", value) }
                }
                if !list.items.isEmpty { list.addItem(.separator()) }
            }
            for way in DatabaseTest.ways(kind) where way.wants == .nothing { add(list, way.title.prefix(1).uppercased() + way.title.dropFirst()) { [weak self] in self?.addFilter(id, way.id, "") } }
            addMenu(menu, "Filter by", list)
        }
        menu.addItem(.separator())
        if n > 0 { add(menu, "Move left") { [weak self] in self?.move(id, before: columns[n - 1]) } }
        if n + 1 < columns.count { add(menu, "Move right") { [weak self] in self?.move(id, before: n + 2 < columns.count ? columns[n + 2] : nil) } }
        let width = grid.grid?.width(n) ?? 100
        add(menu, "Wider") { [weak self] in self?.setWidth(id, width + 24) }
        add(menu, "Narrower") { [weak self] in self?.setWidth(id, width - 24) }
        if current.width(id) != nil { add(menu, "Fit the width to the values") { [weak self] in self?.setWidth(id, nil) } }
        if columns.count > 1 {
            menu.addItem(.separator())
            add(menu, "Hide") { [weak self] in self?.setShown(id, false) }
        }
        return menu
    }

    func rowMenu(_ row: DataRow, _ id: String) -> NSMenu {
        let menu = NSMenu()
        add(menu, "Open “\(row.name)”") { [weak self] in self?.host?.openNote(row.path, inSameTab: false) }
        add(menu, "Rename…") { [weak self] in self?.host?.rename(note: row.path) }
        guard let name = Database.own(id) else { return menu }
        menu.addItem(.separator())
        add(menu, "Copy value") { [weak self] in self?.grid.copy(nil) }
        if row.properties[name]?.isEmpty == false { add(menu, "Clear value") { [weak self] in self.map { $0.grid.clear($0.grid.place) } } }
        if row.properties[name] != nil { add(menu, "Remove “\(name)” from this note") { [weak self] in self?.set(row.path, name, nil) } }
        return menu
    }

    func groupMenu() -> NSMenu {
        let menu = NSMenu(), now = current.group
        add(menu, isBoard ? "No columns" : "No groups", isOn: now == nil) { [weak self] in self?.group(by: nil) }
        if let now {
            let words = SortWords(testKind(now.property))
            menu.addItem(.separator())
            for isDown in [false, true] { add(menu, isDown ? words.down.capitalizedFirst : words.up.capitalizedFirst, isOn: now.isDown == isDown) { [weak self] in self?.changeView { $0.group?.isDown = isDown } } }
        }
        menu.addItem(.separator())
        let all = properties.filter { !["file.name", "file.path"].contains($0) }
        for id in ["file.folder"] + all.filter({ $0 != "file.folder" }) { add(menu, database.title(id), isOn: now?.property == id) { [weak self] in self?.group(by: id) } }
        return menu
    }

    func columnsMenu() -> NSMenu {
        let menu = NSMenu(), shown = Set(result?.columns ?? [])
        func section(_ title: String, _ ids: [String]) {
            guard !ids.isEmpty else { return }
            menu.addItem(.sectionHeader(title: title))
            for id in ids { add(menu, database.title(id), isOn: shown.contains(id)) { [weak self] in self?.setShown(id, !shown.contains(id)) } }
        }
        let own = properties.filter { Database.own($0) != nil }.sorted { database.title($0).localizedStandardCompare(database.title($1)) == .orderedAscending }
        for kind in PropertyKind.allCases { section(kind.name, own.filter { (usualKind(Database.own($0)!) ?? .text) == kind }) }
        section("Formulas", properties.filter { $0.hasPrefix("formula.") })
        section("The file", Database.fileNames.map(\.0))
        return menu
    }

    func layoutMenu() -> NSMenu {
        let menu = NSMenu(), view = current
        for (title, layout) in [("Table", DatabaseView.Layout.table), ("Kanban", .kanban)] { add(menu, title, isOn: view.layout == layout) { [weak self] in self?.show(as: layout) } }
        menu.addItem(.sectionHeader(title: "Lines in a cell"))
        for (title, lines) in [("1 line", 1), ("2 lines", 2), ("3 lines", 3), ("All lines", nil)] as [(String, Int?)] { add(menu, title, isOn: view.lines == lines) { [weak self] in self?.changeView { $0.lines = lines } } }
        menu.addItem(.sectionHeader(title: "Notes shown"))
        for limit in [nil, 10, 25, 50, 100] as [Int?] { add(menu, limit.map { "First \($0)" } ?? "All notes", isOn: view.limit == limit) { [weak self] in self?.changeView { $0.limit = limit } } }
        return menu
    }
}

/// How each way of sorting reads for a kind of property.
struct SortWords {
    let up: String, down: String
    init(_ kind: DatabaseTest.Kind) {
        (up, down) = switch kind {
        case .number: ("smallest first", "largest first")
        case .date: ("oldest first", "newest first")
        case .checkbox: ("unticked first", "ticked first")
        default: ("A to Z", "Z to A")
        }
    }
}

extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }
