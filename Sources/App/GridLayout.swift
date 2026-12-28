import AppKit

/// Everything a database's table draws, and where it goes. Values are worked out as they are needed.
final class GridLayout {
    enum Line: Equatable { case group(Int), row(Int, Int) }

    static let heading: CGFloat = 30, group: CGFloat = 30
    /// Beyond this many, rows are one line high, as measuring them all would be slow.
    private static let mostMeasured = 2000

    let result: DatabaseResult, view: DatabaseView, titles: [String]
    let isGrouped: Bool
    private(set) var lines: [Line] = []
    /// Where each line starts, below the headings, and where the last ends.
    private(set) var tops: [CGFloat] = [0]
    private(set) var lefts: [CGFloat] = [0]
    private let formulas: [String: String], theme: Theme
    private var runs: [String: ExpressionRun] = [:]

    var columns: [String] { result.columns }
    var size: NSSize { NSSize(width: lefts.last!, height: Self.heading + tops.last!) }

    init(_ database: Database, _ view: DatabaseView, _ result: DatabaseResult, folded: Set<String>, room: CGFloat, dragging: (id: String, width: CGFloat)?, _ theme: Theme) {
        (self.view, self.result, self.theme, formulas) = (view, result, theme, database.formulas)
        titles = result.columns.map(database.title)
        isGrouped = view.group != nil
        for (g, group) in result.groups.enumerated() {
            if isGrouped { lines.append(.group(g)) }
            if !isGrouped || !folded.contains(group.key) { lines += group.rows.indices.map { .row(g, $0) } }
        }
        for (n, id) in columns.enumerated() {
            let width = dragging?.id == id ? dragging!.width : view.width(id).map { CGFloat($0) } ?? fitted(n, room)
            lefts.append(lefts.last! + width)
        }
        measure()
    }

    // MARK: Values

    func row(_ line: Int) -> DataRow? {
        guard lines.indices.contains(line), case .row(let g, let n) = lines[line] else { return nil }
        return result.groups[g].rows[n]
    }

    func group(_ line: Int) -> DatabaseResult.Group? {
        guard lines.indices.contains(line) else { return nil }
        switch lines[line] { case .group(let g), .row(let g, _): return result.groups[g] }
    }

    func isGroup(_ line: Int) -> Bool { lines.indices.contains(line) && { if case .group = lines[line] { true } else { false } }() }

    func value(_ row: DataRow, _ id: String) -> DataValue {
        guard id.hasPrefix("formula.") else { return Database.own(id).map { row.properties[$0] ?? .none } ?? row.file(String(id.dropFirst(5))) }
        let run = runs[row.path] ?? ExpressionRun(row, formulas: formulas)
        runs[row.path] = run
        return (try? DatabaseResult.value(id, run)) ?? .none
    }

    func cell(_ row: DataRow, _ column: Int) -> GridCell { GridCell(value(row, columns[column]), columns[column], width: width(column), lines: view.lines, theme) }

    /// The line a note is on, in the same group if it is still there.
    func line(of path: String, in key: String? = nil) -> Int? {
        let all = lines.indices.filter { row($0)?.path == path }
        return all.first { group($0)?.key == key } ?? all.first
    }

    // MARK: Sizes

    func width(_ column: Int) -> CGFloat { lefts[column + 1] - lefts[column] }
    func height(_ line: Int) -> CGFloat { tops[line + 1] - tops[line] }

    /// The line at a distance below the headings.
    func line(at y: CGFloat) -> Int? {
        guard y >= 0, y < tops.last! else { return nil }
        var low = 0, high = lines.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if tops[middle] <= y { low = middle } else { high = middle - 1 }
        }
        return low
    }

    func column(at x: CGFloat) -> Int? { columns.indices.first { x >= lefts[$0] && x < lefts[$0 + 1] } }

    /// Wide enough for its values, though not more than about a third of the room. Only the longest are measured.
    private func fitted(_ column: Int, _ room: CGFloat) -> CGFloat {
        let id = columns[column], rows = result.groups.lazy.flatMap(\.rows).prefix(Self.mostMeasured)
        var longest: [(count: Int, value: DataValue)] = []
        for row in rows {
            let value = value(row, id), count = value.text.utf8.count
            if longest.count < 20 { longest.append((count, value)) } else if let least = longest.indices.min(by: { longest[$0].count < longest[$1].count }), count > longest[least].count { longest[least] = (count, value) }
        }
        let widest = longest.map { GridCell($0.value, id, width: 2000, lines: 1, theme).pieces.last?.frame.maxX ?? 0 }.max() ?? 0
        let title = GridCell.size(PlannerLook.text(titles[column], PlannerLook.font(12, .semibold), .black), width: 1000).width + 34
        return min(max(widest + GridCell.pad.width + 4, title, 70), max(180, (room / 3).rounded()))
    }

    private func measure() {
        let one = GridCell.line(theme) + 2 * GridCell.pad.height
        tops.reserveCapacity(lines.count + 1)
        for (n, line) in lines.enumerated() {
            var height = one
            if case .group = line { height = Self.group } else if view.lines != 1, n < Self.mostMeasured, let row = row(n) {
                for column in columns.indices {
                    // Short values are on one line, without having to be measured.
                    let value = value(row, columns[column]), extra = CGFloat(value.items.count) * 16
                    if CGFloat(value.text.utf8.count) * theme.size + extra > width(column) { height = max(height, cell(row, column).height) }
                }
            }
            tops.append(tops.last! + height)
        }
    }
}
