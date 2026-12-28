import Foundation

/// The settings in a database's file, as written: names with values, in order. What Ragstone does not know is kept, so
/// that another app's settings are still there after a save.
indirect enum Yaml: Equatable {
    /// A number, a date, true, false or null, as it was written.
    case plain(String)
    case text(String), list([Yaml]), map(YamlMap)

    static let null = Yaml.plain("null")

    /// Text or a plain value. Nil for null, lists and maps.
    var string: String? {
        switch self {
        case .text(let s): s
        case .plain(let s): PropertyParser.scalar(s) == .empty ? nil : s
        default: nil
        }
    }

    var number: Double? { if case .plain(let s) = self, case .number(let n) = PropertyParser.scalar(s) { n } else { nil } }
    var items: [Yaml] { if case .list(let items) = self { items } else { [] } }
    var map: YamlMap? { if case .map(let map) = self { map } else { nil } }

    static func number(_ n: Double) -> Yaml { .plain(Property.Value.number(n).typed) }
}

struct YamlMap: Equatable {
    struct Pair: Equatable { var key: String; var value: Yaml }
    private(set) var pairs: [Pair] = []

    subscript(key: String) -> Yaml? {
        get { pairs.first { $0.key == key }?.value }
        set {
            let at = pairs.firstIndex { $0.key == key }
            switch (at, newValue) {
            case (let at?, let value?): pairs[at].value = value
            case (let at?, nil): pairs.remove(at: at)
            case (nil, let value?): pairs.append(Pair(key: key, value: value))
            case (nil, nil): break
            }
        }
    }
}

struct YamlError: LocalizedError, Equatable {
    var message: String
    /// Counted from 1.
    var line: Int
    var errorDescription: String? { "Line \(line): \(message)" }
}

// MARK: Writing

extension Yaml {
    /// The lines of a file that holds this.
    var written: String { lines(0).joined(separator: "\n") + "\n" }

    private func lines(_ indent: Int) -> [String] {
        let space = String(repeating: " ", count: indent)
        switch self {
        case .map(let map) where !map.pairs.isEmpty:
            return map.pairs.flatMap { pair -> [String] in
                let head = space + Self.scalar(pair.key) + ":"
                if let short = pair.value.inline { return [head + " " + short] }
                return [head] + pair.value.lines(indent + 2)
            }
        case .list(let items) where !items.isEmpty:
            return items.flatMap { item -> [String] in
                if let short = item.inline { return [space + "- " + short] }
                var inside = item.lines(indent + 2)
                inside[0] = space + "- " + inside[0].dropFirst(indent + 2)
                return inside
            }
        default: return [space + (inline ?? "")]
        }
    }

    /// On one line, if it can be.
    private var inline: String? {
        switch self {
        case .plain(let s): s
        case .text(let s): Self.scalar(s)
        case .list(let items): items.isEmpty ? "[]" : nil
        case .map(let map): map.pairs.isEmpty ? "{}" : nil
        }
    }

    /// Text, in quotes if it would be read as something else without them.
    private static func scalar(_ s: String) -> String {
        let hasControls = s.unicodeScalars.contains { $0.value < 32 || $0.value == 127 }
        guard hasControls || PropertyBlock.scalar(s) != s else { return s }
        if !hasControls, !s.contains("'") { return "'" + s + "'" }
        return "\"" + s.unicodeScalars.map { c in
            switch c {
            case "\\": "\\\\"
            case "\"": "\\\""
            case "\n": "\\n"
            case "\t": "\\t"
            default: c.value < 32 || c.value == 127 ? String(format: "\\x%02X", c.value) : String(c)
            }
        }.joined() + "\""
    }
}
