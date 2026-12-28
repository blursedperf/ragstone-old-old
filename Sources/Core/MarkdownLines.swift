import Foundation

// A small Markdown parser that works directly on UTF-16 units, so every offset
// it returns can be used as an NSRange without conversion.
//
// It never builds HTML, never follows links, and does a bounded amount of work
// for each line, so a hostile file cannot make the editor hang.

enum LineKind: Equatable {
    case blank, paragraph, rule
    case heading(Int)
    case bullet, ordered
    case task(TaskState)
    case fence, code
    case tableRow, tableDelimiter
    case frontMatter
}

/// What the mark in a task's box means.
enum TaskState: Equatable {
    case open, inProgress, done, cancelled

    /// Nil for a mark with no agreed meaning.
    init?(_ mark: UInt16) {
        switch mark {
        case U.space: self = .open
        case 47: self = .inProgress // "/"
        case 120, 88: self = .done // "x" and "X"
        case U.dash: self = .cancelled
        default: return nil
        }
    }

    /// Whether there is nothing left to do.
    var isClosed: Bool { self == .done || self == .cancelled }
}

/// Everything about a line except its position, so that lines can be compared
/// before and after an edit.
struct LineShape: Equatable {
    var length = 0          // including the line break
    var contentLength = 0   // excluding the line break
    var quoteDepth = 0
    var quoteLength = 0     // units taken by the leading "> > "
    var indentLength = 0    // units of white space after the quote prefix
    var indentColumns = 0
    var markerLength = 0    // "## ", "- ", "12. ", "- [ ] ", "1. [ ] "
    var kind = LineKind.blank
    /// For every line of one.
    var callout: Callout?
    var calloutLength = 0   // "[!note] ", on the first line of one

    var markerStart: Int { quoteLength + indentLength }
    var bodyStart: Int { markerStart + markerLength }
}

struct Line: Equatable {
    var start: Int
    var shape: LineShape
    var range: NSRange { NSRange(location: start, length: shape.length) }
}

/// The UTF-16 units that mean something in Markdown.
enum U {
    static let tab: UInt16 = 9, lf: UInt16 = 10, cr: UInt16 = 13, space: UInt16 = 32
    static let bang: UInt16 = 33, quote: UInt16 = 34, hash: UInt16 = 35, lparen: UInt16 = 40, rparen: UInt16 = 41
    static let star: UInt16 = 42, plus: UInt16 = 43, dash: UInt16 = 45, dot: UInt16 = 46
    static let colon: UInt16 = 58, lt: UInt16 = 60, equal: UInt16 = 61, gt: UInt16 = 62
    static let lbracket: UInt16 = 91, backslash: UInt16 = 92, rbracket: UInt16 = 93
    static let caret: UInt16 = 94, underscore: UInt16 = 95, backtick: UInt16 = 96
    static let pipe: UInt16 = 124, tilde: UInt16 = 126, nbsp: UInt16 = 0xA0
    static let paragraphSeparator: UInt16 = 0x2029

    static func isBlank(_ c: UInt16) -> Bool { c == space || c == tab }
    static func isSpace(_ c: UInt16) -> Bool { c == space || c == tab || c == nbsp || c == lf || c == cr }
    static func isDigit(_ c: UInt16) -> Bool { c >= 48 && c <= 57 }
    static func isPunctuation(_ c: UInt16) -> Bool {
        (33...47).contains(c) || (58...64).contains(c) || (91...96).contains(c) || (123...126).contains(c)
    }
    static func isWord(_ c: UInt16) -> Bool { !isSpace(c) && !isPunctuation(c) }
}

enum LineDiff {
    /// The number of lines that are unchanged at the start and at the end.
    static func common(_ a: [Line], _ b: [Line]) -> (prefix: Int, suffix: Int) {
        let limit = min(a.count, b.count)
        var prefix = 0
        while prefix < limit, a[prefix].shape == b[prefix].shape { prefix += 1 }
        var suffix = 0
        while suffix < limit - prefix, a[a.count - 1 - suffix].shape == b[b.count - 1 - suffix].shape { suffix += 1 }
        return (prefix, suffix)
    }

    /// The index of the line that contains `location`.
    static func index(of location: Int, in lines: [Line]) -> Int {
        var lo = 0, hi = lines.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if lines[mid].start <= location { lo = mid } else { hi = mid - 1 }
        }
        return max(lo, 0)
    }
}
