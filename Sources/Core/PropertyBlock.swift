import Foundation

/// The lines between the --- lines at the top of a note, which can be changed one property at a time. Comments, order
/// and everything else stay as they were written.
struct PropertyBlock: Equatable {
    struct Entry: Equatable {
        var property: Property
        var lines: Range<Int>
        /// Plain enough to be typed in a field. Other values can only be changed as YAML.
        var isSimple: Bool
    }

    let lines: [String]
    let entries: [Entry]
    /// Whether every line was understood. If not, it should be shown as it is written.
    let isPlain: Bool

    init(_ lines: [String]) {
        self.lines = lines
        let found = PropertyParser.entries(lines)
        entries = found.entries
        isPlain = found.isPlain && Set(found.entries.map(\.property.name)).count == found.entries.count
    }

    func entry(_ name: String) -> Entry? { entries.first { $0.property.name == name } }

    // MARK: Changes

    /// Gives a property a value, adding it at the end if it is new.
    func setting(_ name: String, to value: Property.Value) -> PropertyBlock {
        guard let entry = entry(name) else {
            var last = lines.count
            while last > 0, lines[last - 1].allSatisfy(\.isWhitespace) { last -= 1 }
            return replacing(last..<last, with: Self.written(Self.scalar(name), value, comment: ""))
        }
        let old = Array(lines[entry.lines]), (head, rest) = PropertyParser.cut(old[0])!, comment = PropertyParser.comment(rest)
        if case .list(let items) = value, !items.isEmpty {
            if old.count > 1, case .list = entry.property.value { return replacing(entry.lines, with: Self.list(old, items)) }
            if rest.hasPrefix("["), !rest.hasPrefix("[]"), old.count == 1 {
                return replacing(entry.lines, with: [Self.join(head, "[" + items.map { Self.scalar($0, inList: true) }.joined(separator: ", ") + "]", comment)])
            }
        }
        return replacing(entry.lines, with: Self.written(head, value, comment: comment))
    }

    func renaming(_ name: String, to new: String) -> PropertyBlock? {
        guard let entry = entry(name), self.entry(new) == nil, !new.isEmpty else { return nil }
        let line = lines[entry.lines.lowerBound], (head, _) = PropertyParser.cut(line)!
        return replacing(entry.lines.lowerBound..<(entry.lines.lowerBound + 1), with: [Self.scalar(new) + line.dropFirst(head.count)])
    }

    /// With those of another block that it does not have, as they are written there.
    func adding(_ other: PropertyBlock) -> PropertyBlock {
        let new = other.entries.filter { entry($0.property.name) == nil }.flatMap { other.lines[$0.lines] }
        var last = lines.count
        while last > 0, lines[last - 1].allSatisfy(\.isWhitespace) { last -= 1 }
        return replacing(last..<last, with: new)
    }

    func removing(_ name: String) -> PropertyBlock { entry(name).map { replacing($0.lines, with: []) } ?? self }

    private func replacing(_ range: Range<Int>, with new: [String]) -> PropertyBlock {
        var lines = lines
        lines.replaceSubrange(range, with: new)
        return PropertyBlock(lines)
    }

    /// Takes out the items that have gone and adds the new ones at the end, leaving other lines alone.
    private static func list(_ old: [String], _ items: [String]) -> [String] {
        var left = items, indent = "  ", out = [old[0]]
        for line in old.dropFirst() {
            guard let item = PropertyParser.item(line) else { out.append(line); continue }
            indent = String(line.prefix { $0 == " " || $0 == "\t" })
            guard let at = left.firstIndex(of: item) else { continue }
            left.remove(at: at)
            out.append(line)
        }
        return out + left.map { indent + "- " + scalar($0) }
    }

    // MARK: Writing

    private static func written(_ head: String, _ value: Property.Value, comment: String) -> [String] {
        switch value {
        case .empty: [join(head, "", comment)]
        case .text(let s): [join(head, scalar(s), comment)]
        case .list(let items) where !items.isEmpty: [join(head, "", comment)] + items.map { "  - " + scalar($0) }
        case .list: [join(head, "[]", comment)]
        default: [join(head, value.typed, comment)]
        }
    }

    private static func join(_ head: String, _ value: String, _ comment: String) -> String {
        head + ":" + [value, comment].filter { !$0.isEmpty }.map { " " + $0 }.joined()
    }

    /// Text, in quotes if it would be read as something else without them.
    static func scalar(_ s: String, inList: Bool = false) -> String {
        let s = s.split(whereSeparator: \.isNewline).joined(separator: " ")
        let isOdd = s.isEmpty || PropertyParser.scalar(s) != .text(s) || s != s.trimmingCharacters(in: .whitespaces)
            || "!&*{}[],#|>@`\"'%".contains(s.first!) || ["- ", "? ", ": "].contains { s.hasPrefix($0) } || s == "-" || s == "?"
            || s.contains(": ") || s.contains(" #") || s.hasSuffix(":") || (inList && s.contains { ",[]{}".contains($0) })
        return isOdd ? "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" : s
    }
}
