import Foundation

func testTables() {
    typealias Cell = MarkdownTable.Cell
    func found(_ s: String) -> [MarkdownTable.Found] { let u = Array(s.utf16); return MarkdownTable.all(in: BlockParser.parse(u), u) }
    func table(_ s: String) -> MarkdownTable { found(s)[0].table }

    // Reading
    let bed = "| Bed | Crop |\n|:--|--:|\n| 1 | Kale |\n| 2 |"
    let t = table(bed)
    check(t.header == ["Bed", "Crop"] && t.alignments == [.left, .right] && t.rows == [["1", "Kale"], ["2", ""]], "reads a table: \(t)")
    check(table("a | b\n- | -\n1 | 2 | 3").rows == [["1", "2"]], "no outer pipes, and a cell too many")
    check(table("|a \\| b|c|\n|-|-|").header == ["a \\| b", "c"], "a pipe in a cell")
    check(table("|  | x |\n|-|-|").header == ["", "x"], "an empty heading")
    check(found("| a | b |\n| - |").isEmpty && found("```\n|a|\n|-|\n```").isEmpty && found("a\n-").isEmpty, "not tables")
    check(found("x\n\n|a|\n|-|\n|1|\n\n|b|\n|-|\ny").map(\.first) == [2, 6] && found("x\n|a|\n|-|\n|1|\ny")[0].range == NSRange(location: 2, length: 11), "where they are")
    let quoted = found("> |a|\r\n> |-|\r\n> |1|\r\n")[0]
    check(quoted.table.prefix == "> " && quoted.lineBreak == "\r\n" && quoted.table.lines == ["> | a   |", "> | --- |", "> | 1   |"], "in a quote: \(quoted)")

    // Writing
    check(t.lines == ["| Bed | Crop |", "| :-- | ---: |", "| 1   | Kale |", "| 2   |      |"], "lined up: \(t.lines)")
    check(table("|日本|b|\n|:-:|-|\n|abcde|é|").lines == ["| 日本  | b   |", "| :---: | --- |", "| abcde | é   |"], "wide characters: \(table("|日本|b|\n|:-:|-|\n|abcde|é|").lines)")
    check(table(t.lines.joined(separator: "\n")) == t, "reads back the same")
    for cell in [Cell(row: -1, column: 1), Cell(row: 0, column: 1), Cell(row: 1, column: 0), Cell(row: 1, column: 1)] {
        let text = Array(t.lines.joined(separator: "\n").utf16), place = t.place(of: cell), found = MarkdownTable.all(in: BlockParser.parse(text), text)[0]
        let line = BlockParser.parse(text)[found.first + (cell.row < 0 ? 0 : cell.row + 2)]
        check(line.range.contains(place) && MarkdownTable.column(at: place - line.start, in: Array(text[line.range.lowerBound..<(line.start + line.shape.contentLength)])) == cell.column, "the place of \(cell)")
    }
    for text in ["a | b", "two\nlines", "\\", "a\\|b", "x\n"] { check(MarkdownTable.typed(MarkdownTable.written(text)) == text, "typed and back: \(text)") }
    check(MarkdownTable.written(" a\u{2029}b ") == "a<br>b" && MarkdownTable.typed("a<BR />b") == "a\nb", "line breaks")
    check(InlineParser.parse(Array("[[Tools\\|x]]".utf16)).links.first?.name == "Tools", "a link's label in a table")

    // Changing
    func after(_ change: TableChange, _ row: Int, _ column: Int, to: Cell? = nil) -> String? {
        t.changed(change, TableBlock(Cell(row: row, column: column), to)).map { "\($0.table.header.joined(separator: ","))/" + $0.table.rows.map { $0.joined(separator: ",") }.joined(separator: "/") + " \($0.cell.row),\($0.cell.column)" }
    }
    check(after(.rowBelow, 0, 1) == "Bed,Crop/1,Kale/,/2, 1,1" && after(.rowAbove, -1, 0) == "Bed,Crop/,/1,Kale/2, 0,0", "rows")
    check(after(.columnRight, 0, 0) == "Bed,,Crop/1,,Kale/2,, 0,1" && after(.columnLeft, 0, 0) == ",Bed,Crop/,1,Kale/,2, 0,0", "columns")
    check(after(.moveRowDown, 0, 1) == "Bed,Crop/2,/1,Kale 1,1" && after(.moveRowUp, 0, 0) == nil && after(.moveRowDown, 1, 0) == nil && after(.moveRowUp, -1, 0) == nil, "moving rows")
    check(after(.moveColumnRight, 1, 0) == "Crop,Bed/Kale,1/,2 1,1" && after(.moveColumnLeft, 1, 0) == nil, "moving columns")
    check(after(.duplicateRow, 0, 0) == "Bed,Crop/1,Kale/1,Kale/2, 1,0" && after(.duplicateRow, -1, 0) == nil, "duplicating")
    check(after(.deleteRow, 1, 1) == "Bed,Crop/1,Kale 0,1" && after(.deleteRow, -1, 0) == nil && after(.deleteRow, -1, 0, to: Cell(row: 1, column: 0)) == "Bed,Crop/ -1,0", "deleting rows")
    check(after(.deleteColumn, 0, 1) == "Bed/1/2 0,0" && after(.deleteColumn, 0, 0, to: Cell(row: 0, column: 1)) == nil, "deleting columns, but not all")
    check(t.changed(.alignCenter, t.whole)?.table.alignments == [.center, .center] && t.changed(.alignLeft, TableBlock(Cell(row: 0, column: 0))) == nil, "aligning")
    let list = table("|n|\n|-|\n|10|\n||\n|**9**|\n|b|\n|A|")
    check(list.changed(.sortUp, TableBlock(Cell(row: 0, column: 0)))?.table.rows.map { $0[0] } == ["**9**", "10", "A", "b", ""], "sorting")
    check(list.changed(.sortDown, TableBlock(Cell(row: 0, column: 0)))?.table.rows.map { $0[0] } == ["b", "A", "10", "**9**", ""], "sorting down")

    // Copying and pasting
    check(t.text(of: t.whole) == "Bed\tCrop\n1\tKale\n2\t", "copies with tabs")
    check(MarkdownTable.cells(pasted: "a\tb|c\r\n1\t2\r\n") == [["a", "b\\|c"], ["1", "2"]] && MarkdownTable.cells(pasted: bed)?.count == 3 && MarkdownTable.cells(pasted: "a\nb") == nil, "what is pasted")
    let pasted = t.filled(TableBlock(Cell(row: 1, column: 1)), with: [["x", "y"], ["z"]])!
    check(pasted.table.rows == [["1", "Kale", ""], ["2", "x", "y"], ["", "z", ""]] && pasted.block.to == Cell(row: 2, column: 2), "grows to fit")
    check(t.filled(t.whole, with: [["-"]])!.table.rows == [["-", "-"], ["-", "-"]], "one cell fills the block")
    check(t.filled(TableBlock(Cell(row: 0, column: 0)), with: Array(repeating: ["a"], count: 3_000)) == nil, "not past the limit")
}
