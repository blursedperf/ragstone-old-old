import Foundation

/// One `name: value` from the block between --- lines at the top of a note.
struct Property: Equatable {
    enum Value: Equatable {
        case empty, text(String), number(Double), checkbox(Bool), list([String])
        /// As written: 2026-12-28.
        case date(String)
    }
    var name: String
    var value: Value
}

/// Reads the part of YAML that notes use: text, numbers, dates, true and false, and lists.
/// Anything more involved is kept as the text it was written as. Nothing in it is ever run.
enum PropertyParser {
    /// `lines` are those between the --- lines.
    static func parse(_ lines: [String]) -> [Property] { entries(lines).entries.map(\.property) }

    /// Each property with the lines it is on, and whether there was nothing else but comments.
    static func entries(_ lines: [String]) -> (entries: [PropertyBlock.Entry], isPlain: Bool) {
        var found: [PropertyBlock.Entry] = [], isPlain = true
        var i = 0
        while i < lines.count {
            let line = lines[i]
            i += 1
            guard let first = line.first, !first.isWhitespace, first != "#", first != "-", let (name, rest) = split(line) else {
                if !line.allSatisfy(\.isWhitespace), line.trimmingCharacters(in: .whitespaces).first != "#" { isPlain = false }
                continue
            }
            let start = i - 1
            // The lines that belong to this one are indented, or are "- item".
            var below: [String] = []
            while i < lines.count, lines[i].isEmpty || lines[i].first!.isWhitespace || lines[i].hasPrefix("- ") || lines[i] == "-" {
                below.append(lines[i].trimmingCharacters(in: .whitespaces))
                i += 1
            }
            while below.last == "" { below.removeLast() }
            let read = value(rest, below), isList = if case .list = read { true } else { false }
            found.append(.init(property: Property(name: name, value: read), lines: start..<(start + 1 + below.count), isSimple: (below.isEmpty || isList) && !"|>{&*!".contains(rest.first ?? " ")))
            if !isClosed(([uncommented(rest)] + below).joined(separator: " ")) { isPlain = false }
        }
        return (found, isPlain)
    }

    /// Whether quotes and brackets at the start of a value have their other end.
    private static func isClosed(_ s: String) -> Bool {
        guard let first = s.first, let last = s.last else { return true }
        switch first {
        case "\"", "'": return s.count > 1 && last == first
        case "[": return last == "]"
        case "{": return last == "}"
        default: return true
        }
    }

    /// The name as it is written, and what follows its colon.
    static func cut(_ line: String) -> (name: String, rest: String)? {
        guard let (name, rest) = split(line) else { return nil }
        // In quotes, the name read is shorter than the name written.
        if let quote = line.first, quote == "\"" || quote == "'" { return ("\(quote)\(name)\(quote)", rest) }
        return (name, rest)
    }

    /// The comment after a value, with its #.
    static func comment(_ rest: String) -> String { String(rest.dropFirst(uncommented(rest).count)).trimmingCharacters(in: .whitespaces) }

    /// The item on a line of a list. Nil for other lines.
    static func item(_ line: String) -> String? {
        let line = line.trimmingCharacters(in: .whitespaces)
        return line.hasPrefix("- ") ? unquoted(uncommented(line.dropFirst().trimmingCharacters(in: .whitespaces))) : nil
    }

    private static func split(_ line: String) -> (String, String)? {
        if let quote = line.first, quote == "\"" || quote == "'" {
            guard let end = line.dropFirst().firstIndex(of: quote), line[line.index(after: end)...].hasPrefix(":") else { return nil }
            return (String(line[line.index(after: line.startIndex)..<end]), line[line.index(end, offsetBy: 2)...].trimmingCharacters(in: .whitespaces))
        }
        var i = line.startIndex
        while let colon = line[i...].firstIndex(of: ":") {
            let next = line.index(after: colon)
            if next == line.endIndex || line[next].isWhitespace {
                let name = line[..<colon].trimmingCharacters(in: .whitespaces)
                return name.isEmpty ? nil : (name, line[next...].trimmingCharacters(in: .whitespaces))
            }
            i = next
        }
        return nil
    }

    private static func value(_ written: String, _ below: [String]) -> Property.Value {
        let first = uncommented(written)
        if first.isEmpty {
            let items = below.filter { !$0.isEmpty && !$0.hasPrefix("#") }
            if items.isEmpty { return .empty }
            if items.allSatisfy({ $0.hasPrefix("- ") || $0 == "-" }) {
                return .list(items.map { unquoted(uncommented($0.dropFirst().trimmingCharacters(in: .whitespaces))) }.filter { !$0.isEmpty })
            }
            return .text(below.joined(separator: "\n"))
        }
        if first.first == "|" || first.first == ">", first.count <= 3 {
            return .text(below.joined(separator: first.first == "|" ? "\n" : " "))
        }
        if first.hasPrefix("[") {
            let all = ([first] + below).joined(separator: " ")
            if all.hasSuffix("]"), !all.hasPrefix("[[") { return .list(items(all.dropFirst().dropLast())) }
        }
        let whole = ([first] + below).joined(separator: " ")
        let plain = unquoted(whole)
        // In quotes it is text, whatever it looks like.
        return plain == whole ? scalar(plain) : .text(plain)
    }

    static func scalar(_ s: String) -> Property.Value {
        switch s {
        case "true", "True", "TRUE": return .checkbox(true)
        case "false", "False", "FALSE": return .checkbox(false)
        case "null", "Null", "NULL", "~": return .empty
        default: break
        }
        // Most values are words, and patterns are slow to make for each of them.
        guard let first = s.utf8.first, (48...57).contains(first) || first == 43 || first == 45 || first == 46 else { return .text(s) }
        if s.wholeMatch(of: #/\d{4}-\d{2}-\d{2}([T ]\d{2}:\d{2}(:\d{2})?)?/#) != nil { return .date(s) }
        if s.wholeMatch(of: #/[-+]?(\d+(\.\d*)?|\.\d+)([eE][-+]?\d+)?/#) != nil, let n = Double(s), n.isFinite { return .number(n) }
        return .text(s)
    }

    /// The items of [a, "b, c", d].
    private static func items(_ s: Substring) -> [String] {
        var out: [String] = [], item = "", quote: Character?
        for c in s {
            if let open = quote { if c == open { quote = nil } } else if (c == "\"" || c == "'") && item.allSatisfy(\.isWhitespace) { quote = c }
            if c == ",", quote == nil { out.append(item); item = "" } else { item.append(c) }
        }
        return (out + [item]).map { unquoted($0.trimmingCharacters(in: .whitespaces)) }.filter { !$0.isEmpty }
    }

    private static func unquoted(_ s: String) -> String {
        guard s.count >= 2, let quote = s.first, quote == s.last else { return s }
        let inside = String(s.dropFirst().dropLast())
        if quote == "'" { return inside.replacingOccurrences(of: "''", with: "'") }
        if quote == "\"" { return inside.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\") }
        return s
    }

    /// Leaves out a comment, which starts at " #" outside quotes.
    private static func uncommented(_ s: String) -> String {
        if s.hasPrefix("#") { return "" }
        guard let first = s.first else { return s }
        var from = s.startIndex
        if first == "\"" || first == "'", let close = s.dropFirst().firstIndex(of: first) { from = close }
        if first == "[" {
            // Past the last quote that closes, as items can have a # in quotes.
            var quote: Character?
            for i in s.indices {
                if let open = quote { if s[i] == open { (quote, from) = (nil, i) } } else if s[i] == "\"" || s[i] == "'" { quote = s[i] }
            }
        }
        guard let mark = s.range(of: " #", range: from..<s.endIndex) else { return s }
        return s[..<mark.lowerBound].trimmingCharacters(in: .whitespaces)
    }
}
