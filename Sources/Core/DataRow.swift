import Foundation

/// What a database knows about one note.
struct DataRow: Equatable {
    var path: String, name: String, folder: String, ext: String
    var modified = Date(timeIntervalSince1970: 0), created = Date(timeIntervalSince1970: 0)
    var size = 0
    var tags: [String] = [], links: [String] = []
    var properties: [String: DataValue] = [:]

    init(_ path: String) {
        self.path = path
        let full = FolderMap.name(path) as NSString
        (name, ext, folder) = (full.deletingPathExtension, full.pathExtension, FolderMap.folder(path))
    }

    init(_ path: String, _ facts: NoteFacts, _ file: Fingerprint?) {
        self.init(path)
        if let file { (modified, created, size) = (file.modified, file.created, file.bytes) }
        tags = facts.tags
        links = facts.links.filter { !$0.isEmbed && !$0.name.isEmpty }.map(\.name)
        for property in facts.properties { properties[property.name] = DataValue(property.value) }
    }

    /// What `file.` and a name comes to.
    func file(_ name: String) -> DataValue {
        switch name {
        case "name", "basename": .text(self.name)
        case "path": .text(path)
        case "folder": .text(folder)
        case "ext": .text(ext)
        case "mtime": .time(modified)
        case "ctime": .time(created)
        case "size": .number(Double(size))
        case "tags": .list(tags.map(DataValue.text))
        case "links": .list(links.map(DataValue.text))
        default: .none
        }
    }
}

extension DataRow {
    /// The values a property has in notes, the most used first. Each item of a list counts.
    static func values(of name: String, in rows: [DataRow]) -> [(value: DataValue, count: Int)] {
        var found: [String: (value: DataValue, count: Int)] = [:]
        for row in rows {
            let value = row.properties[name] ?? .none
            var seen: Set<String> = []
            for item in value.items where !item.isEmpty {
                let key = item.text.lowercased()
                if seen.insert(key).inserted { found[key, default: (item, 0)].count += 1 }
            }
        }
        return found.values.sorted { $0.count != $1.count ? $0.count > $1.count : DataValue.compare($0.value.text, $1.value.text) == .orderedAscending }
    }
}

extension DataValue {
    /// A list's items, or the one value there is.
    var items: [DataValue] { if case .list(let items) = self { items } else { [self] } }
}
