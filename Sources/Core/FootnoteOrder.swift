import Foundation

/// Keeps footnotes numbered 1, 2, 3 in the order they are read, and "(n 3)" on the footnote it was written about.
/// Changes come in steps, each made to the text the one before leaves.
enum FootnoteOrder {
    /// Numbers the footnotes again where they stand. Those written together are put in their new order. Nil if there is
    /// nothing to do, or one is halfway through being moved. Those written in a sentence have no number to change.
    static func renumber(_ text: String, _ found: Footnotes) -> (edits: [TextEdit], renamed: [String: String])? {
        guard found.isSettled else { return nil }
        let numbered = found.all.filter { $0.label != nil }
        var renamed: [String: String] = [:]
        for (n, footnote) in numbered.enumerated() where footnote.label != String(n + 1) { renamed[footnote.label!] = String(n + 1) }
        func new(_ label: String) -> String { renamed[label] ?? label }
        let written = found.definitions, places = written.map { Int(new($0.label)) ?? 0 }, isInOrder = zip(places, places.dropFirst()).allSatisfy(<)
        if renamed.isEmpty, isInOrder { return nil }

        var edits = numbered.flatMap(\.references).filter { renamed[$0.label] != nil }.map { TextEdit($0.range, "[^\(new($0.label))]") }
        let gaps = zip(written, written.dropFirst()).map { text.cut($0.range.upperBound..<$1.range.lowerBound) }
        if !isInOrder, gaps.allSatisfy({ $0.trimmed.isEmpty }) {
            let sorted = zip(places, written).sorted { $0.0 < $1.0 }.map { definition($0.1, new($0.1.label), text) }
            let gap = Set(gaps).count == 1 ? gaps[0] : "\n"
            edits.append(TextEdit(written[0].range.lowerBound..<written.last!.range.upperBound, sorted.joined(separator: gap)))
        } else {
            edits += written.filter { renamed[$0.label] != nil }.map { TextEdit(marker($0), "[^\(new($0.label))]:") }
        }
        return (edits.sorted { $0.range.location < $1.range.location }, renamed)
    }

    /// The [^1]: of a footnote.
    private static func marker(_ definition: Footnotes.Definition) -> Range<Int> {
        definition.range.lowerBound..<definition.range.lowerBound + definition.label.utf16.count + 4
    }

    /// A footnote as it is written, with another label.
    static func definition(_ definition: Footnotes.Definition, _ label: String, _ text: String) -> String {
        "[^\(label)]:" + text.cut(marker(definition).upperBound..<definition.range.upperBound)
    }

    private static let marked = Pattern(#"^\[\^[^\]\s]+\]:"#)

    /// Where a place in some footnotes is once they are in another order: in the same line, wherever that has gone.
    static func place(_ offset: Int, in old: String, after new: String) -> Int? {
        func words(_ line: String) -> String { marked.removing(from: line) }
        var start = 0, at = 0
        for line in old.components(separatedBy: "\n") {
            let end = start + line.length
            if offset <= end {
                for other in new.components(separatedBy: "\n") {
                    if words(other) == words(line) { return at + max(0, other.length - (end - offset)) }
                    at += other.length + 1
                }
                return nil
            }
            start = end + 1
        }
        return nil
    }

    private static let cross = Pattern(#"\(n\s(\d+)\)"#)

    /// Changes the number in each "(n 3)" whose footnote has moved. `before` is what the footnotes were known by when
    /// the numbers were right.
    static func follow(_ found: Footnotes, from before: [String]) -> [TextEdit] {
        let now = Dictionary(found.keys.enumerated().map { ($1, $0 + 1) }) { first, _ in first }
        return found.all.flatMap { footnote -> [TextEdit] in
            guard let start = footnote.textFrom, footnote.text.contains("(n") else { return [] }
            return cross.all(footnote.text).compactMap { m in
                guard let old = Int(m[1]!), before.indices.contains(old - 1), let new = now[before[old - 1]], new != old, let place = m.range(1) else { return nil }
                return TextEdit(start + place.lowerBound..<start + place.upperBound, String(new))
            }
        }.sorted { $0.range.location < $1.range.location }
    }

    /// What to change after the footnotes were moved, added to or taken from. Nil while one is halfway.
    static func settle(_ text: String, _ found: Footnotes, from before: [String], renumbers: Bool, follows: Bool) -> (steps: [[TextEdit]], keys: [String])? {
        guard found.isSettled else { return nil }
        guard found.keys != before else { return ([], before) }
        guard renumbers, let (edits, renamed) = renumber(text, found) else { return (follows ? [follow(found, from: before)] : [], found.keys) }
        let new = Footnotes(TextEdit.apply(edits, to: text))
        return ([edits] + (follows ? [follow(new, from: before.map { rename($0, renamed) })] : []), new.keys)
    }

    private static func rename(_ key: String, _ renamed: [String: String]) -> String {
        guard key.hasPrefix("label:"), let new = renamed[String(key.dropFirst(6))] else { return key }
        return "label:" + new
    }
}
