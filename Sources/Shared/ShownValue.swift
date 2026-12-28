import Foundation

/// How the values of properties are written for people.
enum ShownValue {
    /// A value as people read it, and the note it links to.
    static func of(_ value: DataValue, _ id: String) -> (text: String, link: String?) {
        switch value {
        case .time(let date): return (Day.today(date).name, nil)
        case .number(let n) where id == "file.size": return (ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file), nil)
        case .text(let s):
            if id == "file.tags" { return ("#" + s, nil) }
            if id == "file.links" { return (FolderMap.name(s), s) }
            if id.hasPrefix("file.") { return (s, nil) }
            if let link = link(s) { return (DataValue.shown(s), link) }
            if case .date = PropertyParser.scalar(s), let day = Day(String(s.prefix(10))) { return (day.name + (s.count > 10 ? " " + s.dropFirst(11).prefix(5) : ""), nil) }
            return (s, nil)
        default: return (value.text, nil)
        }
    }

    /// The note named by text that is nothing but a link.
    private static func link(_ s: String) -> String? {
        let s = s.trimmingCharacters(in: .whitespaces)
        guard s.hasPrefix("[["), s.hasSuffix("]]"), s.count > 4 else { return nil }
        let name = s.dropFirst(2).dropLast(2).prefix { !"|#]".contains($0) }.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }
}
