import Foundation

/// A property that notes have: how many have it, and what it usually holds.
struct PropertyUse: Equatable {
    var name: String, count: Int
    /// Nil if it is empty in every note.
    var kind: PropertyKind?

    /// Every property, in order of name.
    static func all(in rows: [DataRow]) -> [PropertyUse] {
        var found: [String: (count: Int, kinds: [PropertyKind: Int])] = [:]
        for row in rows {
            for (name, value) in row.properties {
                found[name, default: (0, [:])].count += 1
                let value = value.property
                if value != .empty { found[name]!.kinds[PropertyKind(value), default: 0] += 1 }
            }
        }
        return found.map { name, use in
            PropertyUse(name: name, count: use.count, kind: use.kinds.max { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }?.key)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The notes with a value, in order of name. In a list, it is one of the items. Nil finds those where the property is there but empty.
    static func notes(with value: String?, of name: String, in rows: [DataRow]) -> [DataRow] {
        let value = value?.lowercased()
        return rows.filter { row in
            guard let own = row.properties[name] else { return false }
            let items = own.items.filter { !$0.isEmpty }
            return value == nil ? items.isEmpty : items.contains { $0.text.lowercased() == value }
        }.sorted { a, b in
            let order = a.name.localizedStandardCompare(b.name)
            return order == .orderedSame ? a.path < b.path : order == .orderedAscending
        }
    }
}

extension Database {
    /// The notes that have a property, grouped by what it holds.
    init(groupedBy name: String) {
        let id = "note." + name
        var view = DatabaseView(name: name)
        view.columns = ["file.name", id, "file.folder"]
        view.group = .init(property: id)
        self.init(filters: ["file.hasProperty(\(DatabaseTest.quoted(name)))"], view: view)
    }
}
