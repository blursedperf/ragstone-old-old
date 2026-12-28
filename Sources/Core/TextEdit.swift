import Foundation

/// One change to a note's text.
struct TextEdit: Equatable {
    /// In UTF-16 units, before the change.
    var range: NSRange
    var text: String

    /// `edits` are in order and do not overlap.
    static func apply(_ edits: [TextEdit], to units: [UInt16]) -> [UInt16] {
        var units = units
        for e in edits.reversed() { units.replaceSubrange(e.range.lowerBound..<e.range.upperBound, with: Array(e.text.utf16)) }
        return units
    }
}
