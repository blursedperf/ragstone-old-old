import Foundation

/// Where a pane's pages go when they lie side by side. They scroll sideways, and those that would go off an edge fold
/// there into their spines, one beside another.
struct Looseleaf: Equatable {
    static let widest = 704.0

    let count: Int
    let width: Double
    /// How wide a spine is. Narrower if there are too many to leave room for a page.
    let spine: Double
    /// How wide a page is, with its spine. Pages share the room if it is more than they need.
    let page: Double

    init(count: Int, width: Double) {
        (self.count, self.width) = (max(count, 1), max(width, 1))
        spine = min(32, self.width / 2 / Double(self.count)).rounded(.down)
        // With all the others folded, there is still room for the whole of one.
        page = max(min(Self.widest, self.width * 0.85, self.width - Double(self.count - 1) * spine), self.width / Double(self.count)).rounded(.down)
    }

    /// How far they scroll.
    var most: Double { max(0, Double(count) * page - width) }

    func x(_ n: Int, _ offset: Double) -> Double {
        let place = Double(n) * page - min(max(offset, 0), most)
        return max(Double(n) * spine, min(place, width - Double(count - n) * spine))
    }

    /// Whether any of a page can be seen, not only its spine.
    func isOpen(_ n: Int, _ offset: Double) -> Bool { (n + 1 < count ? x(n + 1, offset) : width) - x(n, offset) > spine + 1 }

    /// The nearest offset at which all of a page can be seen.
    func revealing(_ n: Int, from offset: Double) -> Double {
        let last = Double(n) * (page - spine), first = Double(n + 1) * page - width + Double(count - 1 - n) * spine
        return min(max(min(max(offset, first), last), 0), most)
    }

    /// The place between pages nearest to `x`, going by their spines. Nil if that is not on a spine.
    func gap(at x: Double, _ offset: Double) -> Int? {
        (0..<count).last { self.x($0, offset) <= x }.flatMap { x - self.x($0, offset) < spine ? (x - self.x($0, offset) > spine / 2 ? $0 + 1 : $0) : nil }
    }
}
