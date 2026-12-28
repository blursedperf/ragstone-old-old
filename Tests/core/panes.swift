import CoreGraphics
import Foundation

func testPaneTree() {
    typealias Part = PaneTree.Part
    func row(_ parts: (Double, PaneTree)...) -> PaneTree { .split(isRow: true, parts.map { Part(share: $0.0, tree: $0.1) }) }
    func column(_ parts: (Double, PaneTree)...) -> PaneTree { .split(isRow: false, parts.map { Part(share: $0.0, tree: $0.1) }) }
    let one = PaneTree.pane(1)

    // Splitting
    let two = one.adding(2, beside: 1, .right)
    check(two == row((0.5, .pane(1)), (0.5, .pane(2))), "beside")
    check(one.adding(2, beside: 1, .up) == column((0.5, .pane(2)), (0.5, .pane(1))), "above")
    let three = two.adding(3, beside: 2, .right)
    check(three == row((0.5, .pane(1)), (0.25, .pane(2)), (0.25, .pane(3))), "takes half the room in the same row: \(three)")
    let mixed = two.adding(3, beside: 2, .down) // 1 | 2 over 3
    check(mixed == row((0.5, .pane(1)), (0.5, column((0.5, .pane(2)), (0.5, .pane(3))))), "a column in a row")
    check(mixed.adding(4, along: .down) == column((0.5, mixed), (0.5, .pane(4))), "along the window")
    if case .split(true, let parts) = two.adding(3, along: .left) { check(parts.map(\.tree) == [.pane(3), .pane(1), .pane(2)] && parts.allSatisfy { abs($0.share - 1 / 3) < 1e-9 }, "an equal share of the window") }

    // Closing
    check(one.removing(1) == nil && mixed.removing(3) == two && mixed.removing(1) == column((0.5, .pane(2)), (0.5, .pane(3))), "what is left fills the room")
    check(mixed.adding(4, along: .down).removing(4) == mixed, "back as it was")

    // Finding the way
    check(mixed.neighbour(of: 1, .right) == 2 && mixed.neighbour(of: 3, .left) == 1 && mixed.neighbour(of: 3, .up) == 2, "neighbours")
    check(mixed.neighbour(of: 1, .left) == nil && mixed.neighbour(of: 1, .down) == nil && mixed.neighbour(of: 9, .up) == nil, "no neighbour")
    check(mixed.moving(mixed.layout(in: CGRect(x: 0, y: 0, width: 1, height: 1)).dividers.first { !$0.isRow }!, to: 0.3).neighbour(of: 1, .right) == 3, "the one along most of it")

    // Places
    let places = mixed.layout(in: CGRect(x: 0, y: 0, width: 101, height: 61), gap: 1)
    check(places.panes == [1: CGRect(x: 0, y: 0, width: 50, height: 61), 2: CGRect(x: 51, y: 0, width: 50, height: 30), 3: CGRect(x: 51, y: 31, width: 50, height: 30)], "\(places.panes)")
    let lines = places.dividers.map(\.line)
    check(lines == [CGRect(x: 51, y: 30, width: 50, height: 1), CGRect(x: 50, y: 0, width: 1, height: 61)], "\(lines)")
    let odd = three.layout(in: CGRect(x: 0, y: 0, width: 778, height: 10), gap: 1).panes
    check(odd.values.allSatisfy { $0.width == $0.width.rounded() && $0.minX == $0.minX.rounded() } && odd[3]!.maxX == 778, "whole points, to the edge")

    // Sizes
    func shares(_ tree: PaneTree?) -> [Double] { if case .split(_, let parts)? = tree { parts.map { ($0.share * 100).rounded() } } else { [] } }
    check(shares(three.resizing(1, across: true, by: 0.05)) == [55, 20, 25] && shares(three.resizing(3, across: true, by: 0.05)) == [50, 20, 30], "takes from the next, or the one before")
    check(three.resizing(1, across: false, by: 0.05) == nil && shares(three.resizing(1, across: true, by: 5)) == [65, 10, 25], "limits")
    check(shares(mixed.resizing(2, across: true, by: 0.1)) == [40, 60], "through a column")
    check(shares(two.moving(two.layout(in: .zero).dividers[0], to: 0)) == [10, 90], "a divider stops short of the edge")
    check(shares(three.equalised) == [33, 33, 33] && mixed.swapping(1, 3).ids == [3, 2, 1], "equalise and swap")
    check(two.rotating(around: 1) == column((0.5, .pane(1)), (0.5, .pane(2))) && mixed.rotating(around: 2) == row((0.5, .pane(1)), (0.25, .pane(2)), (0.25, .pane(3))), "rotate")

    // Settings
    check(try! JSONDecoder().decode(PaneTree.self, from: JSONEncoder().encode(mixed)) == mixed && mixed.isSound, "saved and read")
    for bad in [row((0.5, one), (0.5, one)), row((.nan, one), (0.5, .pane(2))), row((-1, one), (2, .pane(2))), .split(isRow: true, []), .pane(-1)] { check(!bad.isSound, "damaged: \(bad)") }
}
