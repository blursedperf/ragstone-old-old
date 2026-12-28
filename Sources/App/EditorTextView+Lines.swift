import AppKit

/// For tables and databases, which are drawn over lines of their own.
extension EditorTextView {
    /// Goes to the line before or after some lines, adding one if there is none.
    func goPast(_ range: NSRange, _ end: String, after: Bool) {
        let text = { self.string as NSString }
        var place = after ? NSMaxRange(range) + end.utf16.count : range.location - 1
        if after, NSMaxRange(range) >= text().length { replace(NSRange(location: text().length, length: 0), with: end) }
        if !after, range.location == 0 { replace(NSRange(location: 0, length: 0), with: end); place = 0 }
        if !after, place > 0, text().character(at: place - 1) == U.cr, text().character(at: place) == U.lf { place -= 1 }
        setSelectedRange(NSRange(location: min(place, text().length), length: 0))
        window?.makeFirstResponder(self)
        scrollRangeToVisible(selectedRange())
    }

    /// Puts lines in at the caret, with an empty line to keep them apart from what is above and below. Returns where they start.
    func insertLines(_ lines: [String]) -> Int {
        let text = string as NSString, caret = selectedRange().location, line = text.lineRange(for: NSRange(location: caret, length: 0))
        let written = text.substring(with: line), isEmpty = written.allSatisfy(\.isWhitespace)
        let content = written.trimmingCharacters(in: .newlines).utf16.count, place = isEmpty ? line.location : line.location + content
        let above = text.substring(to: line.location), isApart = !isEmpty || !(above.isEmpty || above.hasSuffix("\n\n") || above == "\n")
        let new = lines.joined(separator: "\n"), gap = isEmpty ? (isApart ? "\n" : "") : "\n\n"
        let below = text.substring(from: place + (isEmpty ? content : 0)), end = below.isEmpty ? "\n" : below.hasPrefix("\n\n") || below == "\n" ? "" : "\n"
        breakUndoCoalescing()
        replace(NSRange(location: place, length: isEmpty ? content : 0), with: gap + new + end)
        return place + gap.utf16.count
    }
}
