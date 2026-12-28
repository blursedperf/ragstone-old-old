import Foundation

/// One way a database shows its notes: the columns, their order, and how they are sorted and grouped. Settings it does
/// not know are kept as they are.
struct DatabaseView: Equatable {
    struct Sort: Equatable { var property: String; var isDown = false }
    enum Layout: String { case table, kanban }

    private(set) var yaml: YamlMap
    static let narrowest = 48.0

    init(name: String) {
        yaml = YamlMap()
        yaml["type"] = .text("table")
        yaml["name"] = .text(name)
    }

    init(_ yaml: YamlMap, number: Int) {
        self.yaml = yaml
        if yaml["type"]?.string == nil { self.yaml["type"] = .text("table") }
        if yaml["name"]?.string?.isEmpty != false { self.yaml["name"] = .text("View \(number)") }
    }

    var name: String {
        get { yaml["name"]?.string ?? "" }
        set { yaml["name"] = .text(newValue) }
    }

    /// Other apps have layouts that Ragstone does not. They show as a table.
    var layout: Layout {
        get { yaml["type"]?.string.flatMap(Layout.init) ?? .table }
        set { yaml["type"] = .text(newValue.rawValue) }
    }

    // MARK: Filters

    var filters: DatabaseFilter? {
        get { yaml["filters"].flatMap(DatabaseFilter.init) }
        set { yaml["filters"] = newValue?.yaml }
    }

    /// Its filters one by one, and whether a note need only pass one of them.
    var tests: (list: [DatabaseFilter], isAny: Bool) {
        get {
            switch filters {
            case nil: ([], false)
            case .all(let parts): (parts, false)
            case .any(let parts): (parts, true)
            case let one?: ([one], false)
            }
        }
        set { filters = newValue.list.isEmpty ? nil : newValue.isAny ? .any(newValue.list) : .all(newValue.list) }
    }

    // MARK: Order

    var sorts: [Sort] {
        get { (yaml["sort"]?.items ?? []).compactMap { Self.sort($0) } }
        set { yaml["sort"] = newValue.isEmpty ? nil : .list(newValue.map(Self.yaml)) }
    }

    var group: Sort? {
        get { yaml["groupBy"].flatMap { value in value.string.map { Sort(property: Database.id($0)) } ?? Self.sort(value) } }
        set { yaml["groupBy"] = newValue.map(Self.yaml) }
    }

    private static func sort(_ yaml: Yaml) -> Sort? {
        guard let map = yaml.map, let property = map["property"]?.string else { return nil }
        return Sort(property: Database.id(property), isDown: map["direction"]?.string?.uppercased() == "DESC")
    }

    private static func yaml(_ sort: Sort) -> Yaml {
        var map = YamlMap()
        map["property"] = .text(sort.property)
        map["direction"] = .text(sort.isDown ? "DESC" : "ASC")
        return .map(map)
    }

    /// What a click on a column's heading does: sorts by it alone, then the other way, then not at all. `adding` keeps
    /// the other sorts.
    mutating func sort(by id: String, adding: Bool = false) {
        guard adding else {
            let first = sorts.first
            sorts = first?.property != id ? [Sort(property: id)] : first!.isDown ? [] : [Sort(property: id, isDown: true)]
            return
        }
        guard let at = sorts.firstIndex(where: { $0.property == id }) else { return sorts.append(Sort(property: id)) }
        if sorts[at].isDown { sorts.remove(at: at) } else { sorts[at].isDown = true }
    }

    // MARK: Columns

    /// Nil if none were chosen, which shows the names and the properties most of the notes have.
    var columns: [String]? {
        get {
            let all = (yaml["order"]?.items ?? []).compactMap(\.string).map(Database.id)
            return all.isEmpty ? nil : all.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        }
        set { yaml["order"] = newValue.map { .list($0.map { .text($0) }) } }
    }

    /// Moves one of the columns shown before another, or to the end.
    mutating func move(_ id: String, before other: String?, in shown: [String]) {
        guard id != other, shown.contains(id) else { return }
        var rest = shown.filter { $0 != id }
        guard let at = other.map({ rest.firstIndex(of: $0) }) ?? rest.count else { return }
        rest.insert(id, at: at)
        columns = rest
    }

    func width(_ id: String) -> Double? {
        guard let all = yaml["columnSize"]?.map else { return nil }
        return all.pairs.first { Database.id($0.key) == id }?.value.number.flatMap { $0 > 0 ? min(max($0, Self.narrowest), 4000) : nil }
    }

    /// Nil makes a column as wide as what is in it.
    mutating func setWidth(_ id: String, _ width: Double?) {
        var all = yaml["columnSize"]?.map ?? YamlMap()
        for pair in all.pairs where Database.id(pair.key) == id { all[pair.key] = nil }
        if let width { all[id] = .number(max(Self.narrowest, width.rounded())) }
        yaml["columnSize"] = all.pairs.isEmpty ? nil : .map(all)
    }

    // MARK: How much

    /// How many lines a cell shows. Nil for all of them.
    var lines: Int? {
        get { yaml["lines"]?.string == "all" ? nil : max(1, yaml["lines"]?.number.map { Int(min($0, 100)) } ?? 1) }
        set { yaml["lines"] = newValue == 1 ? nil : newValue.map { .number(Double($0)) } ?? .text("all") }
    }

    /// The most notes to show.
    var limit: Int? {
        get { yaml["limit"]?.number.flatMap { $0 >= 1 && $0 < 1e9 ? Int($0) : nil } }
        set { yaml["limit"] = newValue.map { .number(Double($0)) } }
    }
}
