import Foundation

/// What a kanban board adds to a view: a column for each value of the property it is grouped by.
enum Board {
    /// The view's groups, and an empty one for each value that only other notes have, so that a card can go to any of
    /// them. The notes without a value come last.
    static func columns(_ view: DatabaseView, _ groups: [DatabaseResult.Group], known: [DataValue]) -> [DatabaseResult.Group] {
        guard let by = view.group else { return groups }
        var all = groups, have = Set(groups.map(\.key))
        for value in known where !value.isEmpty {
            let group = DatabaseResult.Group(value: value, rows: [])
            if have.insert(group.key).inserted { all.append(group) }
        }
        // There is always somewhere to put a card that should have no value.
        if have.insert("").inserted { all.append(.init(value: .none, rows: [])) }
        return all.sorted { a, b in
            if a.value.isEmpty != b.value.isEmpty { return b.value.isEmpty }
            return DataValue.compare(a.value, b.value) == (by.isDown ? .orderedDescending : .orderedAscending)
        }
    }

    /// A note's property once its card has moved from one column to another. A list swaps that item and keeps the
    /// others. Nil takes the property out.
    static func moved(_ now: DataValue, from: DataValue, to: DataValue, isList: Bool) -> Property.Value? {
        func same(_ a: DataValue, _ b: DataValue) -> Bool { a.text.lowercased() == b.text.lowercased() }
        var isList = isList
        if case .list = now { isList = true }
        guard isList else { return to.isEmpty ? nil : to.property }
        var items = now.isEmpty ? [] : now.items.filter { from.isEmpty || !same($0, from) }
        if !to.isEmpty, !items.contains(where: { same($0, to) }) { items.append(to) }
        return items.isEmpty ? nil : .list(items.map(\.text))
    }
}

extension DatabaseView {
    /// A board needs a property for its columns: the one the view is grouped by, or else `property`.
    mutating func show(as layout: Layout, by property: String) {
        self.layout = layout
        if layout == .kanban, group == nil { group = Sort(property: property) }
    }
}
