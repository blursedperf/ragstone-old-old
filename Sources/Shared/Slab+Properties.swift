import Foundation

/// The Properties slab: every property your notes have, then its values, then the notes with that value.
extension DrawbridgeSearch {
    /// More values than this are left to a database.
    private static let mostValues = 60

    /// Stand for a property and a value among the folders that are open. No path starts with a colon.
    static func fold(_ name: String) -> String { ":property:" + name }
    private static func fold(_ name: String, _ value: String) -> String { ":value:" + name + "\0" + value.lowercased() }

    func properties(_ open: Set<String>) -> [DrawbridgeGroup] {
        let rows = rows(), uses = PropertyUse.all(in: rows).map { use in
            (use, PropertyKinds.chosen(use.name, in: root.path) ?? use.kind ?? PropertyKind.guess(use.name))
        }
        return PropertyKind.allCases.map { kind in
            let own = uses.filter { $0.1 == kind }.map(\.0)
            return DrawbridgeGroup(title: kind.name, results: own.flatMap { results(for: $0, kind, open, rows) }, total: own.count, showsCount: true)
        }.filter { !$0.results.isEmpty }
    }

    private func results(for use: PropertyUse, _ kind: PropertyKind, _ open: Set<String>, _ rows: [DataRow]) -> [DrawbridgeResult] {
        let isOpen = open.contains(Self.fold(use.name))
        let head = DrawbridgeResult(title: use.name, detail: "\(use.count)", icon: isOpen ? "chevron.down" : kind.symbol, action: .fold(Self.fold(use.name)), isOpen: isOpen, property: use.name)
        guard isOpen else { return [head] }

        func value(_ title: String, _ count: Int, _ value: String?) -> [DrawbridgeResult] {
            let fold = Self.fold(use.name, value ?? ""), isOpen = open.contains(fold)
            let row = DrawbridgeResult(title: title, detail: "\(count)", icon: isOpen ? "chevron.down" : "chevron.right", action: .fold(fold), indent: 1, isOpen: isOpen)
            return [row] + (isOpen ? PropertyUse.notes(with: value, of: use.name, in: rows).map { found in
                var row = note(found.path)
                (row.indent, row.path) = (2, found.path)
                return row
            } : [])
        }
        let values = DataRow.values(of: use.name, in: rows)
        var results = [head] + values.prefix(Self.mostValues).flatMap { value(Self.shown($0.value), $0.count, $0.value.text) }
        let empty = PropertyUse.notes(with: nil, of: use.name, in: rows).count
        if empty > 0 { results += value("No value", empty, nil) }
        if values.count > Self.mostValues {
            let more = "\(values.count - Self.mostValues) more"
            results.append(DrawbridgeResult(title: hint(more + ": see them all in a new database", phone: more), icon: "tablecells", action: hint(.groupBy(use.name), phone: .none), indent: 1))
        }
        return results
    }

    /// As databases name their groups.
    private static func shown(_ value: DataValue) -> String {
        if case .flag(let on) = value { return on ? "Ticked" : "Not ticked" }
        return ShownValue.of(value, "").text
    }

    func actions(forProperty name: String) -> DrawbridgeGroup {
        var rows = [DrawbridgeResult(title: "Show or Hide Its Values", icon: "list.bullet.indent", action: .fold(Self.fold(name)))]
        #if os(macOS)
        rows.append(DrawbridgeResult(title: "New Database Grouped by “\(name)”", icon: "tablecells", action: .groupBy(name)))
        #endif
        return DrawbridgeGroup(title: name, results: rows)
    }
}
