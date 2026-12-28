import Foundation

/// A database: a `.base` file that says which notes to show and how. It is the same YAML as Obsidian's Bases, so a file
/// reads the same in either app.
struct Database: Equatable {
    private var yaml = YamlMap()
    var views: [DatabaseView]

    /// Shows every note.
    init() { (views, yaml["views"]) = ([DatabaseView(name: "Table")], .null) }

    init(filters: [String], view: DatabaseView) {
        views = [view]
        yaml["filters"] = DatabaseFilter.all(filters.map { .test($0) }).yaml
        yaml["views"] = .null
    }

    init(_ text: String) throws {
        let read = try YamlReader.read(text)
        guard let map = read == .null ? YamlMap() : read.map else { throw YamlError(message: "A database holds settings, as in “name: value”.", line: 1) }
        yaml = map
        // Only keeps their place in the file.
        yaml["views"] = .null
        views = (map["views"]?.items ?? []).enumerated().map { DatabaseView($1.map ?? YamlMap(), number: $0 + 1) }
        if views.isEmpty { views = [DatabaseView(name: "Table")] }
    }

    var text: String {
        var out = yaml
        out["views"] = .list(views.map { .map($0.yaml) })
        return Yaml.map(out).written
    }

    var filters: DatabaseFilter? { yaml["filters"].flatMap(DatabaseFilter.init) }

    var formulas: [String: String] {
        Dictionary((yaml["formulas"]?.map?.pairs ?? []).compactMap { pair in pair.value.string.map { (pair.key, $0) } }, uniquingKeysWith: { a, _ in a })
    }

    // MARK: Properties

    static let fileNames = [("file.name", "Name"), ("file.folder", "Folder"), ("file.path", "Path"), ("file.ext", "Extension"), ("file.mtime", "Modified"),
                            ("file.ctime", "Created"), ("file.size", "Size"), ("file.tags", "Tags"), ("file.links", "Links")]

    /// "court" and "note.court" are the same property. Those of files and formulas keep their prefix.
    static func id(_ name: String) -> String { ["note.", "file.", "formula."].contains { name.hasPrefix($0) } ? name : "note." + name }

    /// The name of a note's own property. Nil for the others.
    static func own(_ id: String) -> String? { id.hasPrefix("note.") ? String(id.dropFirst(5)) : nil }

    /// What a column is called.
    func title(_ id: String) -> String {
        let shown = yaml["properties"]?.map.flatMap { all in ([id] + (Self.own(id).map { [$0] } ?? [])).lazy.compactMap { all[$0]?.map?["displayName"]?.string }.first }
        return shown ?? Self.fileNames.first { $0.0 == id }?.1 ?? String(id.drop { $0 != "." }.dropFirst())
    }
}

/// Which notes to show: a test, or several together.
indirect enum DatabaseFilter: Equatable {
    case test(String), all([DatabaseFilter]), any([DatabaseFilter]), none([DatabaseFilter])

    init?(_ yaml: Yaml) {
        if let text = yaml.string { self = .test(text); return }
        guard let map = yaml.map else { return nil }
        func parts(_ key: String) -> [DatabaseFilter]? {
            guard let value = map[key] else { return nil }
            if case .list(let items) = value { return items.compactMap(DatabaseFilter.init) }
            return DatabaseFilter(value).map { [$0] } ?? []
        }
        if let all = parts("and") { self = .all(all) } else if let any = parts("or") { self = .any(any) } else if let none = parts("not") { self = .none(none) } else { return nil }
    }

    var yaml: Yaml {
        func map(_ key: String, _ parts: [DatabaseFilter]) -> Yaml {
            var map = YamlMap()
            map[key] = .list(parts.map(\.yaml))
            return .map(map)
        }
        return switch self {
        case .test(let text): .text(text)
        case .all(let parts): map("and", parts)
        case .any(let parts): map("or", parts)
        case .none(let parts): map("not", parts)
        }
    }

    /// Every test in it.
    var tests: [String] {
        switch self {
        case .test(let text): [text]
        case .all(let parts), .any(let parts), .none(let parts): parts.flatMap(\.tests)
        }
    }

    /// The tests a note has to pass, whatever else it does.
    var needed: [String] {
        switch self {
        case .test(let text): [text]
        case .all(let parts): parts.compactMap { if case .test(let text) = $0 { text } else { nil } }
        case .any(let parts): parts.count == 1 ? parts[0].needed : []
        case .none: []
        }
    }

    func keeps(_ run: ExpressionRun) throws -> Bool {
        switch self {
        case .test(let text): try text.allSatisfy(\.isWhitespace) || run.holds(text)
        case .all(let parts): try parts.allSatisfy { try $0.keeps(run) }
        case .any(let parts): try parts.isEmpty || parts.contains { try $0.keeps(run) }
        case .none(let parts): try !parts.contains { try $0.keeps(run) }
        }
    }
}
