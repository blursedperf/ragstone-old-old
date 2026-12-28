import AppKit

/// What a kanban board needs: its columns, and what moving a card changes.
extension DatabaseController {
    /// Folders and what else a file has can't be changed by moving a card.
    var canMoveCards: Bool { current.group.flatMap { Database.own($0.property) } != nil }

    func columnName(_ group: DatabaseResult.Group) -> String {
        group.value.isEmpty ? "No " + (current.group.map { database.title($0.property) } ?? "value") : name(of: group)
    }

    func arrangeBoard(_ result: DatabaseResult) {
        guard let by = current.group?.property else { return board.show([], [], lines: 1) { _, _ in .none } }
        // Values that this view's own filters hide too, so that a card can go to any of them.
        var known: [DataValue] = []
        if let name = Database.own(by) {
            let all = DatabaseResult(database, DatabaseView(name: ""), rows)
            known = DataRow.values(of: name, in: all.groups.flatMap(\.rows)).map(\.value)
        }
        let fields = result.columns.filter { $0 != "file.name" && $0 != by }.map { (id: $0, title: database.title($0)) }
        let formulas = database.formulas
        board.show(Board.columns(current, result.groups, known: known), fields, lines: current.lines) { row, id in (try? DatabaseResult.value(id, ExpressionRun(row, formulas: formulas))) ?? .none }
    }

    func show(as layout: DatabaseView.Layout) {
        let property = boardProperty()
        changeView { $0.show(as: layout, by: property) }
    }

    /// What a new board's columns are: a status if the notes have one, or else the first property that suits.
    private func boardProperty() -> String {
        let own = properties.filter { Database.own($0) != nil }
        if let status = own.first(where: { $0.lowercased() == "note.status" }) { return status }
        let shown = Set(result?.columns ?? [])
        return own.first { shown.contains($0) && [.text, .list, .checkbox].contains(testKind($0)) } ?? own.first { [.text, .list].contains(testKind($0)) } ?? "file.folder"
    }

    func move(_ row: DataRow, from: DataValue, to: DataValue) {
        guard let id = current.group?.property, let name = Database.own(id) else { return }
        set(row.path, name, Board.moved(row.properties[name] ?? .none, from: from, to: to, isList: kind(id, row) == .list))
    }
}
