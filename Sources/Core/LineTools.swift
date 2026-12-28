import Foundation

/// What typing Return, and the buttons for a line, do to the line the caret is on.
enum LineTools {
    enum Newline: Equatable {
        /// Clears the item, which had nothing in it.
        case endList(length: Int)
        /// Put after the line break, to go on with a list or quote.
        case goOn(String)
    }

    /// Nil if Return is only a line break here. `kind` is what the whole note says this line is.
    static func newline(in line: [UInt16], at caret: Int, kind: LineKind?) -> Newline? {
        guard let shape = BlockParser.parse(line).first?.shape, (kind ?? shape.kind) == shape.kind, caret >= shape.bodyStart else { return nil }
        let prefix = String(decoding: line[0..<shape.markerStart], as: UTF16.self)
        var marker = String(decoding: line[shape.markerStart..<shape.bodyStart], as: UTF16.self)
        switch shape.kind {
        case .bullet: break
        case .ordered, .task:
            if case .task = shape.kind { marker = marker.dropLast(4) + "[ ] " }
            let digits = marker.prefix(while: \.isNumber)
            if !digits.isEmpty { marker = "\((Int(digits) ?? 0) + 1)" + marker.dropFirst(digits.count) }
        case .paragraph, .blank:
            guard shape.quoteDepth > 0 else { return nil }
            marker = ""
        default: return nil
        }
        return shape.bodyStart >= shape.contentLength ? .endList(length: shape.contentLength) : .goOn(prefix + marker)
    }

    /// Makes a line a task, or checks one off, or opens it again. The line has no line break.
    static func toggleTask(_ line: String) -> String {
        if let changed = TaskLine.changed(line, .toggle(stamp: nil)) { return changed }
        let units = Array(line.utf16), shape = BlockParser.parse(units).first?.shape ?? LineShape()
        let start = String(decoding: units[0..<shape.markerStart], as: UTF16.self)
        switch shape.kind {
        case .bullet, .ordered: return String(decoding: units[0..<shape.bodyStart], as: UTF16.self) + "[ ] " + String(decoding: units[shape.bodyStart...], as: UTF16.self)
        case .heading: return start + "- [ ] " + String(decoding: units[shape.bodyStart...], as: UTF16.self)
        default: return start + "- [ ] " + String(decoding: units[shape.markerStart...], as: UTF16.self)
        }
    }

    /// Goes from plain text through three levels of heading, and back.
    static func nextHeading(_ line: String) -> String {
        let units = Array(line.utf16), shape = BlockParser.parse(units).first?.shape ?? LineShape()
        let start = String(decoding: units[0..<shape.markerStart], as: UTF16.self)
        guard case .heading(let level) = shape.kind else { return start + "# " + String(decoding: units[shape.markerStart...], as: UTF16.self) }
        return start + (level < 3 ? String(repeating: "#", count: level + 1) + " " : "") + String(decoding: units[shape.bodyStart...], as: UTF16.self)
    }

    static func indent(_ line: String) -> String { "\t" + line }

    static func outdent(_ line: String) -> String {
        line.hasPrefix("\t") ? String(line.dropFirst()) : String(line.dropFirst(min(4, line.prefix { $0 == " " }.count)))
    }
}
