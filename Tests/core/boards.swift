import Foundation

func testBoards() {
    func row(_ name: String, _ court: DataValue) -> DataRow {
        var row = DataRow(name + ".md")
        row.properties["court"] = court
        return row
    }
    let rows = [row("a", .text("HL")), row("b", .text("CA")), row("c", .none)]
    var view = DatabaseView(name: "Board")
    view.show(as: .kanban, by: "note.court")
    check(view.layout == .kanban && view.group == .init(property: "note.court"), "a new board has columns")
    let groups = DatabaseResult(Database(), view, rows).groups
    check(Board.columns(view, groups, known: [.text("PC"), .text("hl"), .none]).map(\.value.text) == ["CA", "HL", "PC", ""], "a column for each value, none last")
    check(Board.columns(view, Array(groups.prefix(1)), known: []).map(\.value.text) == ["CA", ""], "and always one for none")
    view.group = .init(property: "note.year", isDown: true)
    view.show(as: .kanban, by: "note.court")
    check(view.group?.property == "note.year", "keeps its own")
    view.show(as: .table, by: "note.court")
    check(view.layout == .table && view.group?.property == "note.year", "back to a table, still grouped")

    let duty = DataValue.text("duty"), both = DataValue.list([duty, .text("neighbour")])
    check(Board.moved(.text("HL"), from: .text("HL"), to: .text("PC"), isList: false) == .text("PC"), "takes the column's value")
    check(Board.moved(.text("HL"), from: .text("HL"), to: .none, isList: false) == nil, "or loses its own")
    check(Board.moved(both, from: duty, to: .text("breach"), isList: true) == .list(["neighbour", "breach"]), "a list keeps its others")
    check(Board.moved(.list([duty]), from: .text("Duty"), to: duty, isList: true) == .list(["duty"]), "no item twice")
    check(Board.moved(.list([duty]), from: duty, to: .none, isList: true) == nil && Board.moved(.none, from: .none, to: duty, isList: true) == .list(["duty"]), "to and from none")
    check(Board.moved(.number(1), from: .number(1), to: .number(2), isList: false) == .number(2) && Board.moved(.flag(false), from: .flag(false), to: .flag(true), isList: false) == .checkbox(true), "numbers and boxes keep their kind")
}
