import Foundation

/// A database that shows in a note: an embedded `.base` file, or one written there in a ```base block.
struct NoteDatabase: Equatable {
    enum Source: Equatable {
        /// The file's name as it is written, and the view to show.
        case file(String, view: String?)
        /// The YAML, whose place is given from the start of `range`.
        case block(String, NSRange)
    }

    var source: Source
    var first: Int, count: Int
    /// Its lines, without the last line break.
    var range: NSRange

    static func all(in lines: [Line], _ units: [UInt16]) -> [NoteDatabase] {
        var found: [NoteDatabase] = [], n = 0
        while n < lines.count {
            let line = lines[n], start = line.start + line.shape.quoteLength, end = line.start + line.shape.contentLength
            defer { n += 1 }
            if line.shape.kind == .paragraph, line.shape.quoteDepth == 0, let embed = Embed.parse(units[(line.start + line.shape.markerStart)..<end]), embed.kind == .database {
                found.append(.init(source: .file(embed.target, view: embed.view), first: n, count: 1, range: NSRange(location: line.start, length: line.shape.contentLength)))
            } else if line.shape.kind == .fence {
                let first = n
                while n + 1 < lines.count, lines[n + 1].shape.kind == .code { n += 1 }
                // One that is never closed goes on to the end of the note.
                guard n + 1 < lines.count, lines[n + 1].shape.kind == .fence, lines[n + 1].shape.quoteDepth == line.shape.quoteDepth else { continue }
                n += 1
                guard line.shape.quoteDepth == 0, isBase(units[start..<end]) else { continue }
                let last = lines[n], inside = (line.start + line.shape.length)..<last.start
                found.append(.init(source: .block(String(decoding: units[inside], as: UTF16.self), NSRange(location: inside.lowerBound - line.start, length: inside.count)),
                                   first: first, count: n - first + 1, range: NSRange(location: line.start, length: last.start + last.shape.contentLength - line.start)))
            }
        }
        return found
    }

    private static func isBase(_ fence: ArraySlice<UInt16>) -> Bool {
        guard fence.count < 40 else { return false }
        return String(decoding: fence, as: UTF16.self).trimmingCharacters(in: .whitespaces).drop { $0 == "`" || $0 == "~" }.trimmingCharacters(in: .whitespaces).lowercased() == "base"
    }
}

/// Keeps the text of a note apart from lines that something is drawn over, such as a table or a database.
enum DrawnLines {
    enum Side { case above, below }

    static func contains(_ range: NSRange, _ caret: NSRange) -> Bool { caret.location >= range.location && NSMaxRange(caret) <= NSMaxRange(range) }

    /// Takes all of what a selection from outside goes into.
    static func snapped(_ new: NSRange, from old: NSRange, round ranges: [NSRange], byMouse: Bool) -> NSRange {
        guard new.length > 0 else { return new }
        var lo = new.location, hi = NSMaxRange(new)
        for range in ranges {
            let start = range.location, end = NSMaxRange(range)
            guard lo < start || hi > end else { continue } // All within it: something found there.
            // A key that makes the selection smaller goes past it, rather than back over it.
            if hi > start, hi < end { hi = !byMouse && hi < NSMaxRange(old) && lo == old.location ? start : end }
            if lo > start, lo < end { lo = !byMouse && lo > old.location && hi == NSMaxRange(old) ? end : start }
        }
        return NSRange(location: lo, length: max(0, hi - lo))
    }

    /// The side on which a change would join other text to these lines, if it would.
    static func joined(_ range: NSRange, by change: NSRange, _ new: String, in text: NSString) -> Side? {
        func isBreak(_ place: Int) -> Bool { place < 0 || place >= text.length || [U.lf, U.cr].contains(text.character(at: place)) }
        if change.location == NSMaxRange(range), !(new.isEmpty ? isBreak(NSMaxRange(change)) : new.first!.isNewline) { return .below }
        if NSMaxRange(change) == range.location, change.length > 0, !(new.isEmpty ? isBreak(change.location - 1) : new.last!.isNewline) { return .above }
        return nil
    }
}
