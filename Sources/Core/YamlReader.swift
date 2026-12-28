import Foundation

/// Reads the YAML that database files use: maps, lists, text, numbers, and the short forms [a, b] and {a: b}. Anchors
/// and tags, which can make a small file unfold into an enormous one or name types to build, are refused.
struct YamlReader {
    static let mostBytes = 1_000_000
    private static let deepest = 40
    private var lines: [String]
    private var at = 0

    static func read(_ text: String) throws -> Yaml {
        guard text.utf8.count <= mostBytes else { throw YamlError(message: "This file is too large to be a database.", line: 1) }
        var reader = YamlReader(lines: text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n"))
        if let first = reader.next(), first.text == "---" { reader.at += 1 }
        guard let first = reader.next() else { return .null }
        let value = try reader.block(first.indent, 0)
        if let rest = reader.next(), rest.text != "..." { throw reader.error("This is not lined up with what is above it.") }
        return value
    }

    private init(lines: [String]) { self.lines = lines }
    private func error(_ message: String) -> YamlError { YamlError(message: message, line: at + 1) }

    /// The next line with something on it, without its comment. Skips to it.
    private mutating func next() -> (indent: Int, text: String)? {
        while at < lines.count {
            let line = lines[at], indent = line.prefix { $0 == " " }.count, text = Self.uncommented(String(line.dropFirst(indent)))
            if !text.isEmpty { return (indent, text) }
            at += 1
        }
        return nil
    }

    /// Up to a # that starts a comment, which one inside quotes does not.
    private static func uncommented(_ s: String) -> String {
        var quote: Character?, before: Character = " "
        var isEscaped = false
        for i in s.indices {
            let c = s[i]
            if let open = quote {
                if isEscaped { isEscaped = false } else if c == "\\", open == "\"" { isEscaped = true } else if c == open { quote = nil }
            } else if (c == "\"" || c == "'") && " [{,:-(".contains(before) { quote = c } else if c == "#", before == " " || before == "\t" {
                return s[..<i].trimmingCharacters(in: .whitespaces)
            }
            before = c
        }
        return s.trimmingCharacters(in: .whitespaces)
    }

    // MARK: Lines

    private mutating func block(_ indent: Int, _ depth: Int) throws -> Yaml {
        guard depth < Self.deepest else { throw error("There are too many levels.") }
        guard let line = next() else { return .null }
        if line.text == "-" || line.text.hasPrefix("- ") { return try list(indent, depth) }
        if Self.split(line.text) != nil { return try map(indent, depth) }
        at += 1
        return try value(line.text, below: indent, depth)
    }

    private mutating func list(_ indent: Int, _ depth: Int) throws -> Yaml {
        var items: [Yaml] = []
        while let line = next(), line.indent == indent, line.text == "-" || line.text.hasPrefix("- ") {
            let raw = lines[at].dropFirst(indent + 1), inside = indent + 1 + raw.prefix { $0 == " " }.count
            if line.text == "-" {
                at += 1
                if let below = next(), below.indent > indent { items.append(try block(below.indent, depth + 1)) } else { items.append(.null) }
            } else {
                // What follows the dash is read as if it were a line of its own.
                lines[at] = String(repeating: " ", count: inside) + raw.drop { $0 == " " }
                items.append(try block(inside, depth + 1))
            }
        }
        if let line = next(), line.indent > indent { throw error("This is not lined up with what is above it.") }
        return .list(items)
    }

    private mutating func map(_ indent: Int, _ depth: Int) throws -> Yaml {
        var map = YamlMap()
        while let line = next(), line.indent == indent, line.text != "..." {
            if lines[at].dropFirst(indent).hasPrefix("\t") { throw error("Lines are indented with spaces, not tabs.") }
            guard let (key, rest) = Self.split(line.text) else { throw error("Expected a name and a colon.") }
            guard map[key] == nil else { throw error("“\(key)” is here twice.") }
            at += 1
            if !rest.isEmpty { map[key] = try value(rest, below: indent, depth); continue }
            guard let below = next(), below.indent > indent || (below.indent == indent && (below.text == "-" || below.text.hasPrefix("- "))) else { map[key] = .null; continue }
            map[key] = try block(below.indent, depth + 1)
        }
        if let line = next(), line.indent > indent { throw error("This is not lined up with what is above it.") }
        return .map(map)
    }

    /// A value that starts on a line already passed, and may go on over lines further in than `indent`.
    private mutating func value(_ first: String, below indent: Int, _ depth: Int) throws -> Yaml {
        if first.first == "|" || first.first == ">" { return folded(first, below: indent) }
        var text = first
        func isWhole(_ s: String) -> Bool {
            var flow = YamlFlow(s)
            return (try? flow.whole(depth)) != nil
        }
        let isFlow = "[{\"'".contains(first.first!)
        while let line = next(), line.indent > indent, !isFlow || !isWhole(text) {
            if !isFlow, Self.split(line.text) != nil { throw error("This is not lined up with what is above it.") }
            text += " " + line.text
            at += 1
        }
        guard isFlow else {
            if "&*!%@`".contains(first.first!) { throw YamlError(message: "A value that starts with “\(first.first!)” needs quotes around it.", line: at) }
            return Self.plain(text)
        }
        var flow = YamlFlow(text)
        do { return try flow.whole(depth) } catch { throw YamlError(message: (error as? YamlError)?.message ?? "", line: at) }
    }

    /// Lines kept as they are after |, or joined after >.
    private mutating func folded(_ mark: String, below indent: Int) -> Yaml {
        var found: [String] = [], inside: Int?
        while at < lines.count {
            let line = lines[at], own = line.prefix { $0 == " " }.count, isBlank = line.allSatisfy(\.isWhitespace)
            if !isBlank, own <= indent { break }
            if !isBlank, inside == nil { inside = own }
            found.append(isBlank ? "" : String(line.dropFirst(min(own, inside ?? own))))
            at += 1
        }
        while found.last == "" { found.removeLast() }
        return .text(found.joined(separator: mark.first == "|" ? "\n" : " ") + (mark.contains("-") || found.isEmpty ? "" : "\n"))
    }

    // MARK: Parts of a line

    /// A name and what follows its colon.
    static func split(_ line: String) -> (key: String, rest: String)? {
        if let quote = line.first, quote == "\"" || quote == "'" {
            var flow = YamlFlow(line)
            guard let key = try? flow.quoted(), flow.rest.hasPrefix(":"), flow.rest.count == 1 || flow.rest.dropFirst().first == " " else { return nil }
            return (key, flow.rest.dropFirst().trimmingCharacters(in: .whitespaces))
        }
        guard let first = line.first, !"[{".contains(first) else { return nil }
        if line.hasSuffix(":"), !line.contains(": ") { return (String(line.dropLast()), "") }
        guard let colon = line.range(of: ": ") else { return nil }
        return (String(line[..<colon.lowerBound]), line[colon.upperBound...].trimmingCharacters(in: .whitespaces))
    }

    static func plain(_ s: String) -> Yaml { PropertyParser.scalar(s) == .text(s) ? .text(s) : .plain(s) }
}

/// The short forms, and text in quotes.
struct YamlFlow {
    private let s: [Character]
    private var i = 0

    init(_ s: String) { self.s = Array(s) }
    var rest: String { String(s[i...]) }

    mutating func whole(_ depth: Int) throws -> Yaml {
        let value = try value(depth)
        skip()
        guard i == s.count else { throw YamlError(message: "“\(rest)” is not expected here.", line: 0) }
        return value
    }

    private mutating func skip() { while i < s.count, s[i] == " " { i += 1 } }

    private mutating func value(_ depth: Int) throws -> Yaml {
        guard depth < 40 else { throw YamlError(message: "There are too many levels.", line: 0) }
        skip()
        guard i < s.count else { throw YamlError(message: "The value ends too soon.", line: 0) }
        switch s[i] {
        case "\"", "'": return .text(try quoted())
        case "[":
            var items: [Yaml] = []
            try each("]") { try items.append($0.value(depth + 1)) }
            return .list(items)
        case "{":
            var map = YamlMap()
            try each("}") { flow in
                let key = "\"'".contains(flow.s[flow.i]) ? try flow.quoted() : flow.word(isKey: true)
                flow.skip()
                guard flow.i < flow.s.count, flow.s[flow.i] == ":" else { return map[key] = .null }
                flow.i += 1
                map[key] = try flow.value(depth + 1)
            }
            return .map(map)
        default:
            let word = word(isKey: false)
            guard !word.isEmpty else { throw YamlError(message: "“\(s[i])” is not expected here.", line: 0) }
            return YamlReader.plain(word)
        }
    }

    private mutating func each(_ close: Character, _ read: (inout YamlFlow) throws -> Void) throws {
        i += 1
        while true {
            skip()
            guard i < s.count else { throw YamlError(message: "“\(close)” is missing.", line: 0) }
            if s[i] == close { i += 1; return }
            try read(&self)
            skip()
            guard i < s.count, s[i] == "," || s[i] == close else { throw YamlError(message: "“\(close)” is missing.", line: 0) }
            if s[i] == "," { i += 1 }
        }
    }

    private mutating func word(isKey: Bool) -> String {
        let start = i
        while i < s.count, !",]}[{".contains(s[i]), !(isKey && s[i] == ":") { i += 1 }
        return String(s[start..<i]).trimmingCharacters(in: .whitespaces)
    }

    mutating func quoted() throws -> String {
        let quote = s[i]
        var out = ""
        i += 1
        while i < s.count {
            let c = s[i]
            i += 1
            if c == quote {
                guard quote == "'", i < s.count, s[i] == "'" else { return out }
                i += 1
                out.append("'")
            } else if c == "\\", quote == "\"", i < s.count {
                let next = s[i]
                i += 1
                switch next {
                case "n": out.append("\n")
                case "t": out.append("\t")
                case "x", "u":
                    let digits = next == "x" ? 2 : 4
                    guard i + digits <= s.count, let code = UInt32(String(s[i..<(i + digits)]), radix: 16), let scalar = Unicode.Scalar(code) else { throw YamlError(message: "“\\\(next)” is not followed by a character’s number.", line: 0) }
                    out.unicodeScalars.append(scalar)
                    i += digits
                default: out.append(next)
                }
            } else { out.append(c) }
        }
        throw YamlError(message: "A quote is not closed.", line: 0)
    }
}
