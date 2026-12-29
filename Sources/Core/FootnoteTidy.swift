import Foundation

/// Puts footnotes at the bottom of a note in the order they are read, and adds new ones.
enum FootnoteTidy {
    struct Options {
        var renumbers = true
        /// Turns ^[those written in a sentence] into numbered ones.
        var convertsInline = false
    }

    private static let bibliography = Pattern(#"^#{1,6}[ \t]+(?:(?:[ivxlc]+|[a-z]|\d+)[.)]?[ \t]+|\([a-z]+\)[ \t]+)?(?:bibliography|reference list|references)[ \t]*\r?$"#, ignoringCase: true, lines: true)

    /// A note's bibliography stays below its footnotes. Without one, they go at the end.
    static func bottom(_ text: String, _ found: Footnotes) -> Int {
        bibliography.all(text).first { m in !found.excluded.contains { $0.contains(m.from) } }?.from ?? text.length
    }

    // MARK: Tidying

    /// Nothing but footnotes, their labels and the empty lines round them is changed. Nil if that could not be made
    /// sure of, and then nothing should be. `renamed` has the new label of each that was given one.
    static func tidy(_ text: String, _ options: Options = Options()) -> (edits: [TextEdit], renamed: [String: String])? {
        let found = Footnotes(text)
        guard !found.definitions.isEmpty || options.convertsInline && !found.inlines.isEmpty else { return ([], [:]) }
        // A comment that is never closed would take in whatever came to be below it.
        guard !found.definitions.contains(where: { $0.text.components(separatedBy: "%%").count.isMultiple(of: 2) }) else { return nil }
        var edits: [TextEdit] = [], renamed: [String: String] = [:], written: [String] = []
        var used = Set(found.definitions.map(\.label) + found.references.map(\.label)), placed: Set<Int> = [], number = 0

        for footnote in found.all where footnote.inline == nil || options.convertsInline {
            number += 1
            var label = footnote.label ?? String(number)
            if options.renumbers { label = String(number) } else if footnote.label == nil {
                var n = number
                while used.contains(String(n)) { n += 1 }
                label = String(n)
            }
            used.insert(label)
            if let old = footnote.label, old != label { renamed[old] = label }
            edits += footnote.references.filter { $0.label != label }.map { TextEdit($0.range, "[^\(label)]") }
            if let inline = footnote.inline {
                edits.append(TextEdit(inline.range, "[^\(label)]"))
                written.append("[^\(label)]: " + inline.text.replacingOccurrences(of: "\n", with: " "))
            } else if let definition = footnote.definition {
                placed.insert(definition.range.lowerBound)
                written.append(line(definition, label, text))
            }
        }
        // Those with no number in the text are kept, below the rest, under labels of their own.
        var taken = Set(found.all.compactMap { $0.label.map { renamed[$0] ?? $0 } } + (options.renumbers ? (0...number).map(String.init) : []))
        for definition in found.definitions where !placed.contains(definition.range.lowerBound) {
            var label = definition.label, n = 1
            while taken.contains(label) { label = "\(definition.label)-\(n)"; n += 1 }
            taken.insert(label)
            written.append(line(definition, label, text))
        }
        edits = (edits + moves(text, found, written)).filter { text.cut($0.range.lowerBound..<$0.range.upperBound) != $0.text }.sorted { $0.range.location < $1.range.location }
        return keeps(text, TextEdit.apply(edits, to: text)) ? (edits, renamed) : nil
    }

    private static func line(_ definition: Footnotes.Definition, _ label: String, _ text: String) -> String {
        let written = FootnoteOrder.definition(definition, label, text)
        return written.hasSuffix("\r") ? String(written.dropLast()) : written
    }

    /// Takes the footnotes from where they are, and writes them at the bottom.
    private static func moves(_ text: String, _ found: Footnotes, _ written: [String]) -> [TextEdit] {
        let units = Array(text.utf16), end = text.contains("\r\n") ? "\r\n" : "\n", bottom = bottom(text, found)
        func isSpace(_ n: Int) -> Bool { [9, 10, 13, 32].contains(units[n]) }
        /// Past the last thing written before a place.
        func after(_ place: Int) -> Int { var n = place; while n > 0, isSpace(n - 1) { n -= 1 }; return n }
        /// The start of the next line with something on it.
        func before(_ place: Int) -> Int {
            var n = place, line = place
            while n < units.count, isSpace(n) { n += 1; if units[n - 1] == U.lf { line = n } }
            return n == units.count ? n : line
        }
        var groups: [Range<Int>] = []
        for range in found.definitions.map(\.range) {
            if let last = groups.last, before(last.upperBound) >= range.lowerBound, (last.upperBound <= bottom) == (range.lowerBound < bottom) { groups[groups.count - 1] = last.lowerBound..<range.upperBound } else { groups.append(range) }
        }
        var edits: [TextEdit] = [], start = after(bottom)
        for group in groups {
            let from = after(group.lowerBound), to = before(group.upperBound)
            if group.lowerBound < bottom, to >= bottom { start = from; continue }
            edits.append(TextEdit(from..<to, from == 0 ? "" : to == units.count ? end : end + end))
        }
        let block = (start == 0 ? "" : end + end) + written.joined(separator: end) + (bottom == units.count ? end : end + end)
        return edits + [TextEdit(start..<bottom, block)]
    }

    // MARK: Making sure

    /// Whether a note still has the same text outside its footnotes, and the same text in each of them.
    static func keeps(_ old: String, _ new: String) -> Bool {
        let a = essence(old), b = essence(new)
        return a.body == b.body && a.footnotes == b.footnotes
    }

    private static func essence(_ text: String) -> (body: [Substring], footnotes: [String]) {
        let found = Footnotes(text), marks = found.references.map(\.range) + found.inlines.map(\.range)
        let cuts = found.definitions.map { TextEdit($0.range, " ") } + marks.map { TextEdit($0, "[^]") }
        let body = TextEdit.apply(cuts.sorted { $0.range.location < $1.range.location }, to: text)
        func words(_ s: String) -> [Substring] { s.split(whereSeparator: \.isWhitespace) }
        return (words(body), (found.definitions.map(\.text) + found.inlines.map(\.text)).map { words($0).joined(separator: " ") }.sorted())
    }

    // MARK: Adding one

    struct New {
        var steps: [[TextEdit]]
        /// Just after its number, and where its text is to be written.
        var reference: Int, text: Int
    }

    /// Adds an empty footnote. Its number goes after the punctuation at the caret (AGLC4 r 1.1.2). Nil in code, in
    /// another footnote, and where it could not be added safely.
    static func add(_ text: String, at caret: Int, _ options: Options = Options(), follows: Bool = true) -> New? {
        let found = Footnotes(text), units = Array(text.utf16)
        guard !found.excluded.contains(where: { $0.contains(caret) && caret > $0.lowerBound }), !found.definitions.contains(where: { caret >= $0.range.lowerBound && caret <= $0.range.upperBound }),
              !found.inlines.contains(where: { caret > $0.range.lowerBound && caret < $0.range.upperBound }) else { return nil }
        var at = caret
        while at > 0, units[at - 1] == 32 || units[at - 1] == 9 { at -= 1 }
        // Spaces that start a line stay before it.
        if at == 0 || units[at - 1] == U.lf { at = caret }
        let marks = Set(".,;:!?’”'\"".utf16)
        while at < units.count, marks.contains(units[at]) { at += 1 }

        let used = Set(found.definitions.map(\.label) + found.references.map(\.label))
        var label = "new", n = 1
        if options.renumbers { while used.contains(label) { label += "-" } } else {
            while used.contains(String(n)) { n += 1 }
            label = String(n)
        }
        let bottom = bottom(text, found), end = text.contains("\r\n") ? "\r\n" : "\n"
        let place = TextEdit(at..<at, "[^\(label)]")
        // At the end of all, or just above the bibliography. Tidying puts it in its place.
        let stub = TextEdit(max(at, bottom)..<max(at, bottom), end + end + "[^\(label)]: " + end + (bottom < units.count ? end : ""))
        var steps = [place.range == stub.range ? [TextEdit(at..<at, place.text + stub.text)] : [place, stub]]
        var now = TextEdit.apply(steps[0], to: text)
        // In front of ``` or [^1]: it would make them something else.
        let after = Footnotes(now)
        guard after.definitions.count == found.definitions.count + 1, after.excluded.count == found.excluded.count else { return nil }
        if follows {
            steps.append(FootnoteOrder.follow(after, from: found.keys))
            now = TextEdit.apply(steps[1], to: now)
        }
        guard let (edits, renamed) = tidy(now, options) else { return nil }
        steps.append(edits)
        now = TextEdit.apply(edits, to: now)
        guard let new = Footnotes(now).all.first(where: { $0.label == renamed[label] ?? label }), let start = new.textFrom, let reference = new.references.first else { return nil }
        return New(steps: steps.filter { !$0.isEmpty }, reference: reference.range.upperBound, text: start)
    }
}
