import Foundation

/// The hours a day's timeline shows, and where things go on it. Heights are from 0 at the top to 1.
struct PlanHours: Equatable {
    var first = 6
    var last = 22

    var start: Int { first * 60 }
    var end: Int { last * 60 }
    var count: Int { last - first }

    func height(_ minute: Int) -> Double { Double(min(max(minute, start), end) - start) / Double(end - start) }

    /// The minute at a height, to the quarter hour.
    func minute(_ height: Double, _ rule: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> Int {
        let step = Double(TimeRange.step), minute = Double(start) + height * Double(end - start)
        return min(max(Int((minute / step).rounded(rule) * step), start), end)
    }

    /// Where something this long would start if its top were at a height.
    func start(_ height: Double, length: Int) -> Int { min(minute(height), max(start, end - length)) }

    func shows(_ time: TimeRange) -> Bool { time.end > start && time.start < end }

    /// What is drawn down the hours from one height to another. It is never less than a quarter hour.
    func drawn(_ a: Double, _ b: Double) -> TimeRange {
        let from = min(minute(min(a, b), .down), end - TimeRange.step)
        return TimeRange(from, max(from + TimeRange.step, minute(max(a, b), .up)))
    }

    /// Puts things that overlap side by side: the column each is in, and how many there are.
    /// `times` are in order of when they start.
    static func columns(_ times: [TimeRange]) -> [(column: Int, of: Int)] {
        var places: [(column: Int, of: Int)] = [], ends: [Int] = [], first = 0
        func close() {
            for i in first..<places.count { places[i].of = ends.count }
            (first, ends) = (places.count, [])
        }
        for time in times {
            if let latest = ends.max(), time.start >= latest { close() }
            let column = ends.firstIndex { $0 <= time.start } ?? ends.count
            if column == ends.count { ends.append(time.end) } else { ends[column] = time.end }
            places.append((column, 1))
        }
        close()
        return places
    }
}

extension TimeRange {
    /// Times are drawn and moved by the quarter hour.
    static let step = 15
    /// The last minute that can be written.
    static let last = 24 * 60 - 1

    /// "1h 30m"
    var length: String {
        let (hours, minutes) = (end - start).quotientAndRemainder(dividingBy: 60)
        return [hours > 0 ? "\(hours)h" : "", minutes > 0 ? "\(minutes)m" : ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
