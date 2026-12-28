import Foundation


/// Which marks of a line show: those of whatever the caret is beside, such as one bold word or a list's bullet. The
/// rest of the line stays as it will be read.
enum Reveal {
    /// The parts of the line that `selection` touches, counted from the start of the line.
    static func parts(of line: Line, _ units: [UInt16], touching selection: NSRange) -> Set<Range<Int>> {
        let s = line.shape
        var parts: [Range<Int>] = []
        if s.quoteLength > 0 { parts.append(0..<s.quoteLength) }
        switch s.kind {
        case .rule, .fence: parts.append(whole(s))
        case .heading, .bullet, .ordered, .task: parts.append(marker(s))
        default: if s.calloutLength > 0 { parts.append(callout(s)) }
        }
        if s.kind != .code, s.kind != .frontMatter, s.kind != .fence, s.bodyStart < s.contentLength {
            let body = Array(units[(line.start + s.bodyStart)..<(line.start + s.contentLength)])
            parts += InlineParser.parse(body).marks.map { ($0.of.lowerBound + s.bodyStart)..<($0.of.upperBound + s.bodyStart) }
        }
        let place = NSRange(location: selection.location - line.start, length: selection.length)
        return Set(parts.filter { touches($0, place) })
    }

    /// Being right before or after it counts.
    static func touches(_ part: Range<Int>, _ selection: NSRange) -> Bool {
        selection.location <= part.upperBound && NSMaxRange(selection) >= part.lowerBound
    }

    static func whole(_ s: LineShape) -> Range<Int> { 0..<s.contentLength }
    static func callout(_ s: LineShape) -> Range<Int> { s.markerStart..<(s.markerStart + s.calloutLength) }

    /// A heading's marks take in the space after them. A list's do not, so its bullet is there as soon as an item is begun.
    static func marker(_ s: LineShape) -> Range<Int> {
        if case .heading = s.kind { return s.markerStart..<s.bodyStart }
        return s.markerStart..<max(s.markerStart, s.bodyStart - 1)
    }
}
