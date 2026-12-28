import AppKit

/// Which notes a view shows: a row for each filter, which reads as a sentence. The table follows as it is typed.
final class FilterPanel: DatabasePanel {
    private enum Item { case test(DatabaseTest); case other(DatabaseFilter) }

    private var items: [Item] = []
    private var isAny = false
    /// The filters when they were last read or written, to tell when something else has changed them.
    private var written: DatabaseFilter?
    private var saving: Timer?

    init(_ owner: DatabaseController) {
        super.init(.filter, owner)
        read()
        // Straight to choosing one.
        if items.isEmpty { items = [.test(start("note"))] }
        rebuild()
    }

    required init?(coder: NSCoder) { nil }

    private func read() {
        written = owner.current.filters
        let (list, any) = owner.current.tests
        items = list.map { if case .test(let text) = $0 { .test(DatabaseTest(text, kind: owner.testKind)) } else { .other($0) } }
        isAny = any && list.count > 1
    }

    override func refresh() {
        guard owner.current.filters != written else { return }
        read()
        rebuild()
    }

    /// A new filter: the first of a note's own properties that shows, or its folder.
    private func start(_ id: String) -> DatabaseTest {
        let id = owner.result?.columns.first { Database.own($0) != nil } ?? "file.folder"
        return DatabaseTest(property: id, way: DatabaseTest.first(owner.testKind(id)).id)
    }

    // MARK: Saving

    /// Those that are finished. One that still needs its value is left out until it has it.
    private func save() {
        saving?.invalidate()
        saving = nil
        let list: [DatabaseFilter] = items.compactMap {
            switch $0 {
            case .test(let test): test.expression(owner.testKind(test.property)).map { .test($0) }
            case .other(let filter): filter
            }
        }
        var new = owner.current
        new.tests = (list, isAny)
        guard new.filters != owner.current.filters else { return }
        written = new.filters
        owner.changeView { $0.tests = (list, self.isAny) }
    }

    /// What was typed a moment ago is kept when the drop-down closes.
    func finish() { if saving != nil { save() } }

    private func change(_ n: Int, focusing key: String? = nil, _ test: DatabaseTest) {
        items[n] = .test(test)
        save()
        rebuild(focusing: key)
    }

    // MARK: Rows

    override func makeRows() -> [Row] {
        var rows: [Row] = items.enumerated().map { n, item in
            let first: NSView
            if n == 1 {
                first = choice("join", isAny ? "or" : "and", label: "Match") { [unowned self] in
                    let menu = NSMenu()
                    for any in [false, true] { menu.addItem(WorkItem(any ? "or: any one of them" : "and: all of them", isOn: isAny == any) { self.isAny = any; self.save(); self.rebuild() }) }
                    return menu
                }
            } else { first = PlannerText(n == 0 ? "Where" : isAny ? "or" : "and") }
            let cross = remove("remove:\(n)", "Remove this filter") { [unowned self] in
                items.remove(at: n)
                save()
                rebuild(focusing: items.isEmpty ? "add" : "property:\(max(0, n - 1))")
            }
            switch item {
            case .other(let filter): return [(first, 62), (PlannerText(Self.words(filter)), nil), (cross, 26)]
            case .test(let test): return [(first, 62)] + parts(n, test) + [(cross, 26)]
            }
        }
        let add = PlannerButton("add", "Add filter", symbol: "plus") { [unowned self] in
            items.append(.test(start("note")))
            rebuild(focusing: "property:\(items.count - 1)")
        }
        var last: Row = [(add, add.width)]
        if !items.isEmpty {
            let clear = PlannerButton("clear", "Clear all", .bare) { [unowned self] in
                items = []
                save()
                rebuild(focusing: "add")
            }
            last.append((clear, clear.width))
        }
        rows.append(last)
        if let all = owner.database.filters, !all.tests.isEmpty { rows.append([(PlannerText("Every view here also needs: " + Self.words(all)), nil)]) }
        return rows
    }

    private func parts(_ n: Int, _ test: DatabaseTest) -> Row {
        let kind = owner.testKind(test.property), way = DatabaseTest.way(test.way, kind)
        let property = choice("property:\(n)", test.property.isEmpty ? "Expression" : owner.database.title(test.property), label: "Property") { [unowned self] in
            propertyMenu(test.property, extra: "Expression…") { id in
                if id.isEmpty { return self.change(n, focusing: "value:\(n)", DatabaseTest(property: "", way: "", value: test.expression(kind) ?? "")) }
                let new = self.owner.testKind(id), keeps = new == kind && !test.property.isEmpty
                self.change(n, focusing: "way:\(n)", DatabaseTest(property: id, way: keeps ? test.way : DatabaseTest.first(new).id, value: keeps ? test.value : ""))
            }
        }
        if test.property.isEmpty { return [(property, 110), (field(n, "court == \"HCA\"", "Expression", test.value), nil)] }
        let ways = choice("way:\(n)", way?.title ?? "is", label: "Test") { [unowned self] in
            let menu = NSMenu()
            for each in DatabaseTest.ways(kind) {
                menu.addItem(WorkItem(each.title, isOn: each.id == test.way) {
                    self.change(n, focusing: each.wants == .nothing ? "way:\(n)" : "value:\(n)", DatabaseTest(property: test.property, way: each.id, value: each.wants == way?.wants ? test.value : ""))
                })
            }
            return menu
        }
        var row: Row = [(property, nil), (ways, nil)]
        guard let way, way.wants != .nothing else { return row }
        let hint = switch way.wants { case .number: "A number"; case .date: "28 Dec 2026"; case .days: "Days"; default: "A value" }
        let shown = way.wants == .date ? Day(test.value)?.name ?? test.value : test.value
        row.append((field(n, hint, "Value", shown), nil))
        if way.wants == .days { row.append((PlannerText("days"), 32)) }
        let options = way.wants == .text ? options(test.property) : []
        if !options.isEmpty {
            let list = PlannerButton("list:\(n)", "", symbol: "chevron.down", tip: "Values in your notes") { [unowned self] in
                let menu = NSMenu()
                for value in options { menu.addItem(WorkItem(GridCell.shown(.text(value), "").text, isOn: value == test.value) { self.change(n, focusing: "value:\(n)", DatabaseTest(property: test.property, way: test.way, value: value)) }) }
                if let button = PlannerStops.inside(self).first(where: { $0.key == "list:\(n)" }) { menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 2), in: button) }
            }
            row.append((list, 26))
        }
        return row
    }

    private func options(_ id: String) -> [String] {
        if let name = Database.own(id) { return Array(owner.values(of: name).prefix(40)) }
        return ["file.folder", "file.tags"].contains(id) ? owner.fileValues(id) : []
    }

    private func field(_ n: Int, _ hint: String, _ label: String, _ text: String) -> NSView {
        let field = PlannerField("value:\(n)", hint, text, label: label) { [weak self] _ in self?.save() }
        field.onChange = { [weak self, weak field] in
            guard let self, let field, case .test(var test) = self.items[n] else { return }
            test.value = field.stringValue
            // Dates are typed as anywhere else.
            if let way = DatabaseTest.way(test.way, self.owner.testKind(test.property)), way.wants == .date, case .date(let day)? = PropertyKind.date.read(test.value) { test.value = day }
            self.items[n] = .test(test)
            self.saving?.invalidate()
            self.saving = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: false) { [weak self] _ in self?.save() }
        }
        return PlannerFieldBox(field)
    }

    private static func words(_ filter: DatabaseFilter) -> String {
        func join(_ parts: [DatabaseFilter], _ word: String) -> String { parts.map { if case .test(let text) = $0 { text } else { "(" + words($0) + ")" } }.joined(separator: " \(word) ") }
        return switch filter {
        case .test(let text): text
        case .all(let parts): join(parts, "and")
        case .any(let parts): join(parts, "or")
        case .none(let parts): "not " + join(parts, "or")
        }
    }
}
