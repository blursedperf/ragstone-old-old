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

    /// The one change that turns `old` into `new`, no longer than it need be. Nil if they are the same.
    static func between(_ old: [UInt16], _ new: [UInt16]) -> TextEdit? {
        guard old != new else { return nil }
        let most = min(old.count, new.count)
        var start = 0, end = 0
        while start < most, old[start] == new[start] { start += 1 }
        // Never between the two halves of a character.
        if start > 0, UTF16.isLeadSurrogate(old[start - 1]) { start -= 1 }
        while end < most - start, old[old.count - 1 - end] == new[new.count - 1 - end] { end += 1 }
        if end > 0, UTF16.isTrailSurrogate(old[old.count - end]) { end -= 1 }
        return TextEdit(range: NSRange(location: start, length: old.count - end - start), text: String(decoding: new[start..<(new.count - end)], as: UTF16.self))
    }
}
