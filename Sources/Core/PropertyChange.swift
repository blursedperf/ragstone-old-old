import Foundation

/// Changes one property of a note from outside it, leaving the rest of the note as it is written.
enum PropertyChange {
    enum Problem: LocalizedError {
        case notPlain
        var errorDescription: String? { "Its properties are written in a way that Ragstone can only change as text. Open the note to change them." }
    }

    /// A nil value takes the property out, and the block with it if that was the last. Returns nil if nothing changes.
    static func edit(_ units: [UInt16], _ name: String, to value: Property.Value?) throws -> TextEdit? {
        guard let (block, range) = block(units) else {
            guard let value else { return nil }
            return TextEdit(range: NSRange(location: 0, length: 0), text: "---\n" + PropertyBlock([]).setting(name, to: value).lines.map { $0 + "\n" }.joined() + "---\n")
        }
        guard block.isPlain else { throw Problem.notPlain }
        let new = value.map { block.setting(name, to: $0) } ?? block.removing(name)
        guard new != block else { return nil }
        if new.lines.allSatisfy({ $0.allSatisfy(\.isWhitespace) }) {
            // With nothing in it, the block goes too, and the line break after it.
            let end = NSMaxRange(range)
            return TextEdit(range: NSRange(location: 0, length: min(units.count, end + (end < units.count && units[end] == 13 ? 2 : 1))), text: "")
        }
        let line = units.dropFirst(3).first == 13 ? "\r\n" : "\n"
        return TextEdit(range: range, text: (["---"] + new.lines + ["---"]).joined(separator: line))
    }

    /// The properties in a note's text, and the lines they are on with the --- round them.
    static func block(_ units: [UInt16]) -> (block: PropertyBlock, range: NSRange)? {
        let front = BlockParser.parse(units).prefix { $0.shape.kind == .frontMatter }
        guard front.count >= 2, let last = front.last else { return nil }
        let lines = front.dropFirst().dropLast().map { String(decoding: units[$0.start..<($0.start + $0.shape.contentLength)], as: UTF16.self) }
        return (PropertyBlock(lines), NSRange(location: 0, length: last.start + last.shape.contentLength))
    }
}
