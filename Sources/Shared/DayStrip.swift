import Foundation

/// A week to choose a day from, shown as a row of the Drawbridge.
struct DayStrip {
    struct Item { var day: Day; var hasNote: Bool; var hasTasks: Bool }
    var items: [Item]
    var chosen: Day
    var today: Day
}
