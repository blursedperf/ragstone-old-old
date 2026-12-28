import CoreGraphics
import Foundation

/// How the panes are laid out: a pane, or a row or column of them, each with its share of the room.
/// The rules are Reedlight's. Nothing here knows about windows, so it can be tested alone.
indirect enum PaneTree: Equatable, Codable {
    case pane(Int)
    case split(isRow: Bool, [Part])

    struct Part: Equatable, Codable {
        var share: Double
        var tree: PaneTree
    }

    enum Side: Int, CaseIterable {
        case left, right, up, down
        var isAcross: Bool { self == .left || self == .right }
        var isBefore: Bool { self == .left || self == .up }
    }

    /// The smallest share of its row or column a pane can be given.
    static let least = 0.1

    /// In reading order.
    var ids: [Int] {
        switch self {
        case .pane(let id): [id]
        case .split(_, let parts): parts.flatMap(\.tree.ids)
        }
    }

    // MARK: Where things are

    /// The line between two parts of a split, and the room those two have together.
    struct Divider: Equatable {
        /// The split it is in, as places from the top of the tree, and the part before the line.
        var path: [Int]
        var index: Int
        var isRow: Bool
        var line: CGRect
        var room: CGRect
    }

    /// Each pane's place, measured from the top left, with lines `gap` wide between them.
    func layout(in box: CGRect, gap: CGFloat = 0) -> (panes: [Int: CGRect], dividers: [Divider]) {
        var panes: [Int: CGRect] = [:], dividers: [Divider] = []
        func add(_ tree: PaneTree, _ box: CGRect, _ path: [Int]) {
            guard case .split(let isRow, let parts) = tree else {
                if case .pane(let id) = tree { panes[id] = box }
                return
            }
            let length = max(0, (isRow ? box.width : box.height) - gap * CGFloat(parts.count - 1))
            var before = 0.0, places: [CGRect] = []
            for (n, part) in parts.enumerated() {
                // Whole points, so that text and lines stay sharp.
                let edge = { (share: Double) in gap > 0 ? (length * share).rounded() : length * share }
                let from = edge(before), to = edge(before + part.share), start = from + gap * CGFloat(n)
                before += part.share
                places.append(isRow ? CGRect(x: box.minX + start, y: box.minY, width: to - from, height: box.height)
                                    : CGRect(x: box.minX, y: box.minY + start, width: box.width, height: to - from))
                add(part.tree, places[n], path + [n])
            }
            for n in parts.indices.dropLast() {
                let place = places[n]
                let line = isRow ? CGRect(x: place.maxX, y: box.minY, width: gap, height: box.height) : CGRect(x: box.minX, y: place.maxY, width: box.width, height: gap)
                dividers.append(Divider(path: path, index: n, isRow: isRow, line: line, room: place.union(places[n + 1])))
            }
        }
        add(self, box, [])
        return (panes, dividers)
    }

    /// The nearest pane beyond one side of another: the one that lies along most of it.
    func neighbour(of id: Int, _ side: Side) -> Int? {
        let places = layout(in: CGRect(x: 0, y: 0, width: 1, height: 1)).panes
        guard let me = places[id] else { return nil }
        let tiny = 1e-6
        let found = ids.compactMap { other -> (id: Int, gap: CGFloat, along: CGFloat, off: CGFloat)? in
            guard other != id, let it = places[other] else { return nil }
            let gap = switch side {
            case .left: me.minX - it.maxX
            case .right: it.minX - me.maxX
            case .up: me.minY - it.maxY
            case .down: it.minY - me.maxY
            }
            let along = side.isAcross ? min(me.maxY, it.maxY) - max(me.minY, it.minY) : min(me.maxX, it.maxX) - max(me.minX, it.minX)
            guard gap > -tiny, along > tiny else { return nil }
            return (other, gap, along, side.isAcross ? abs(it.midY - me.midY) : abs(it.midX - me.midX))
        }
        return found.min { a, b in
            if abs(a.gap - b.gap) > tiny { return a.gap < b.gap }
            if abs(a.along - b.along) > tiny { return a.along > b.along }
            return a.off < b.off - tiny
        }?.id
    }

    // MARK: Changes

    /// Puts a new pane at one side of another, which gives it half its room.
    func adding(_ new: Int, beside id: Int, _ side: Side) -> PaneTree {
        replacing(id) { .split(isRow: side.isAcross, Self.pair(new, $0, side)) }.tidied
    }

    /// Puts a new pane along one side of the whole window, with the share it would have as one more of them.
    func adding(_ new: Int, along side: Side) -> PaneTree {
        var share = 0.5
        if case .split(side.isAcross, let parts) = self { share = 1 / Double(parts.count + 1) }
        var parts = Self.pair(new, self, side)
        for n in parts.indices { parts[n].share = parts[n].tree == .pane(new) ? share : 1 - share }
        return PaneTree.split(isRow: side.isAcross, parts).tidied
    }

    private static func pair(_ new: Int, _ old: PaneTree, _ side: Side) -> [Part] {
        let parts = [Part(share: 0.5, tree: .pane(new)), Part(share: 0.5, tree: old)]
        return side.isBefore ? parts : parts.reversed()
    }

    /// Nil if it was the only pane.
    func removing(_ id: Int) -> PaneTree? {
        switch self {
        case .pane(let own): return own == id ? nil : self
        case .split(let isRow, let parts):
            let left = parts.compactMap { part in part.tree.removing(id).map { Part(share: part.share, tree: $0) } }
            return left.isEmpty ? nil : PaneTree.split(isRow: isRow, left).tidied
        }
    }

    func swapping(_ a: Int, _ b: Int) -> PaneTree {
        switch self {
        case .pane(let id): .pane(id == a ? b : id == b ? a : id)
        case .split(let isRow, let parts): .split(isRow: isRow, parts.map { Part(share: $0.share, tree: $0.tree.swapping(a, b)) })
        }
    }

    var equalised: PaneTree {
        guard case .split(let isRow, let parts) = self else { return self }
        return .split(isRow: isRow, parts.map { Part(share: 1 / Double(parts.count), tree: $0.tree.equalised) })
    }

    /// Turns the row a pane is in into a column, or a column into a row.
    func rotating(around id: Int) -> PaneTree {
        guard case .split(let isRow, let parts) = self else { return self }
        if parts.contains(where: { $0.tree == .pane(id) }) { return PaneTree.split(isRow: !isRow, parts).tidied }
        return PaneTree.split(isRow: isRow, parts.map { Part(share: $0.share, tree: $0.tree.rotating(around: id)) }).tidied
    }

    /// Makes a pane wider or taller by a share of its row or column, taken from the pane after it, or
    /// before it at the end. Nil if there is nothing to take.
    func resizing(_ id: Int, across: Bool, by amount: Double) -> PaneTree? {
        guard case .split(let isRow, var parts) = self, let n = parts.firstIndex(where: { $0.tree.ids.contains(id) }) else { return nil }
        if let inner = parts[n].tree.resizing(id, across: across, by: amount) {
            parts[n].tree = inner
            return .split(isRow: isRow, parts)
        }
        guard isRow == across, parts.count > 1 else { return nil }
        let other = n < parts.count - 1 ? n + 1 : n - 1, both = parts[n].share + parts[other].share
        let share = max(min(Self.least, both / 2), min(both - min(Self.least, both / 2), parts[n].share + amount))
        guard abs(share - parts[n].share) > 1e-9 else { return nil }
        (parts[n].share, parts[other].share) = (share, both - share)
        return .split(isRow: isRow, parts)
    }

    /// Moves a divider, given how much of the two parts' room should be before it, from 0 to 1.
    func moving(_ divider: Divider, to place: Double) -> PaneTree { moving(divider.path[...], divider.index, to: place) }

    private func moving(_ path: ArraySlice<Int>, _ index: Int, to place: Double) -> PaneTree {
        guard case .split(let isRow, var parts) = self else { return self }
        if let first = path.first {
            guard parts.indices.contains(first) else { return self }
            parts[first].tree = parts[first].tree.moving(path.dropFirst(), index, to: place)
        } else if parts.indices.contains(index + 1) {
            let both = parts[index].share + parts[index + 1].share, share = both * min(max(place, Self.least), 1 - Self.least)
            (parts[index].share, parts[index + 1].share) = (share, both - share)
        }
        return .split(isRow: isRow, parts)
    }

    private func replacing(_ id: Int, _ make: (PaneTree) -> PaneTree) -> PaneTree {
        switch self {
        case .pane(let own): own == id ? make(self) : self
        case .split(let isRow, let parts): .split(isRow: isRow, parts.map { Part(share: $0.share, tree: $0.tree.replacing(id, make)) })
        }
    }

    // MARK: Keeping it simple

    /// A split of one becomes what it holds, a row in a row joins it, and shares add up to 1.
    var tidied: PaneTree {
        guard case .split(let isRow, let parts) = self else { return self }
        var flat: [Part] = []
        for part in parts {
            let tree = part.tree.tidied
            if case .split(isRow, let inner) = tree { flat += inner.map { Part(share: $0.share * part.share, tree: $0.tree) } } else { flat.append(Part(share: part.share, tree: tree)) }
        }
        if flat.count == 1 { return flat[0].tree }
        let total = flat.reduce(0) { $0 + $1.share }
        return .split(isRow: isRow, flat.map { Part(share: total > 0 ? $0.share / total : 1 / Double(flat.count), tree: $0.tree) })
    }

    /// For one read from settings: every pane is there once, and every share makes sense.
    var isSound: Bool {
        func check(_ tree: PaneTree) -> Bool {
            guard case .split(_, let parts) = tree else { return true }
            return !parts.isEmpty && parts.allSatisfy { $0.share.isFinite && $0.share > 0 && $0.share <= 1 && check($0.tree) }
        }
        return Set(ids).count == ids.count && ids.allSatisfy { (1...1_000_000).contains($0) } && ids.count <= 64 && check(self)
    }
}
