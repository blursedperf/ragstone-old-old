import Foundation

/// What a view shows: its notes, chosen, sorted and in groups.
struct DatabaseResult: Equatable {
    struct Group: Equatable {
        /// What its notes share. Nothing for the notes without a value.
        var value: DataValue
        var rows: [DataRow]
        /// Tells it from the others.
        var key: String { value.text.lowercased() }
    }

    private(set) var columns: [String] = []
    /// Only one, with no value, if they are not grouped.
    private(set) var groups: [Group] = []
    /// How many notes were found. One can be in several groups, and not all may be shown.
    private(set) var total = 0
    /// What is wrong with a filter or formula. Every note is shown until it is put right.
    private(set) var problem: String?

    init(_ database: Database, _ view: DatabaseView, _ rows: [DataRow]) {
        let formulas = database.formulas, filters = [database.filters, view.filters].compactMap { $0 }
        problem = Self.problem(filters, formulas)
        // Each note's values are worked out at most once.
        var found = rows.map { ExpressionRun($0, formulas: formulas) }
        if problem == nil {
            do { found = try found.filter { run in try filters.allSatisfy { try $0.keeps(run) } } } catch { problem = error.localizedDescription }
        }
        func value(_ run: ExpressionRun, _ id: String) -> DataValue { (try? Self.value(id, run)) ?? .none }

        let sorts = view.sorts
        // Dates are read once, not each time two are compared.
        let keys = found.map { run in sorts.map { sort in { value in value.date.map { .time($0) } ?? value }(value(run, sort.property)) } }
        let order = found.indices.sorted { a, b in
            for (n, sort) in sorts.enumerated() {
                let (x, y) = (keys[a][n], keys[b][n])
                // Notes without a value go last, whichever way it is sorted.
                if x.isEmpty != y.isEmpty { return y.isEmpty }
                let way = DataValue.compare(x, y)
                if way != .orderedSame { return (way == .orderedAscending) != sort.isDown }
            }
            let names = DataValue.compare(found[a].row.name, found[b].row.name)
            return names == .orderedSame ? found[a].row.path < found[b].row.path : names == .orderedAscending
        }
        found = order.map { found[$0] }
        total = found.count
        if let limit = view.limit { found = Array(found.prefix(limit)) }
        columns = view.columns ?? Self.usual(found.map(\.row))

        guard let by = view.group else { groups = [Group(value: .none, rows: found.map(\.row))]; return }
        var places: [String: Int] = [:]
        for run in found {
            let value = value(run, by.property)
            // A list puts its note under each of its items.
            for item in value.isEmpty ? [.none] : value.items {
                let group = Group(value: item.isEmpty ? .none : item, rows: [run.row])
                if let at = places[group.key] {
                    if groups[at].rows.last?.path != run.row.path { groups[at].rows.append(run.row) }
                } else {
                    places[group.key] = groups.count
                    groups.append(group)
                }
            }
        }
        groups.sort { a, b in
            if a.value.isEmpty != b.value.isEmpty { return b.value.isEmpty }
            return DataValue.compare(a.value, b.value) == (by.isDown ? .orderedDescending : .orderedAscending)
        }
    }

    static func value(_ id: String, _ run: ExpressionRun) throws -> DataValue {
        if let own = Database.own(id) { return run.row.properties[own] ?? .none }
        return id.hasPrefix("file.") ? run.row.file(String(id.dropFirst(5))) : try run.formula(String(id.dropFirst(8)))
    }

    /// The names, and up to five properties that most of the notes have.
    private static func usual(_ rows: [DataRow]) -> [String] {
        var uses: [String: Int] = [:]
        for row in rows { for name in row.properties.keys { uses[name, default: 0] += 1 } }
        return ["file.name"] + uses.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(5).map { "note." + $0.key }
    }

    private static func problem(_ filters: [DatabaseFilter], _ formulas: [String: String]) -> String? {
        for test in filters.flatMap(\.tests) where !test.allSatisfy(\.isWhitespace) {
            do { _ = try Expression.read(test) } catch { return "The filter “\(test)” is not understood: \(error.localizedDescription)." }
        }
        for (name, text) in formulas.sorted(by: { $0.key < $1.key }) {
            do { _ = try Expression.read(text) } catch { return "The formula “\(name)” is not understood: \(error.localizedDescription)." }
        }
        return nil
    }
}
