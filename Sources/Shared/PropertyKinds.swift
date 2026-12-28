import Foundation

/// What the notes of a folder use as properties: the names, their usual kinds and their values. A kind chosen by hand
/// is remembered for the folder.
struct PropertyKinds {
    private static let key = "propertyKinds"
    let folder: String
    let notes: [[Property]]

    init(_ finder: FileFinder?) { (folder, notes) = (finder?.root.path ?? "", finder?.properties() ?? []) }

    /// The most used first.
    private static func ranked(_ all: [String]) -> [String] {
        var uses: [String: Int] = [:]
        for name in all { uses[name, default: 0] += 1 }
        let names = uses.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return names.sorted { uses[$0]! > uses[$1]! }
    }

    var names: [String] { Self.ranked(notes.flatMap { $0.map(\.name) }) }

    func values(of name: String) -> [String] {
        Self.ranked(notes.flatMap { $0.filter { $0.name == name } }.flatMap { property -> [String] in
            if case .list(let items) = property.value { items } else { [property.value.typed] }
        }.filter { !$0.isEmpty && $0.count < 200 })
    }

    static func chosen(_ name: String, in folder: String) -> PropertyKind? {
        ((Session.defaults.dictionary(forKey: key)?[folder] as? [String: String])?[name]).flatMap(PropertyKind.init)
    }

    static func choose(_ kind: PropertyKind, for name: String, in folder: String) {
        var all = Session.defaults.dictionary(forKey: key) ?? [:], kinds = all[folder] as? [String: String] ?? [:]
        kinds[name] = kind.rawValue
        all[folder] = kinds
        Session.defaults.set(all, forKey: key)
    }

    /// The kind this name usually has.
    func usual(_ name: String) -> PropertyKind? {
        Self.chosen(name, in: folder) ?? Self.ranked(notes.flatMap { $0.filter { $0.name == name && $0.value != .empty } }.map { PropertyKind($0.value).rawValue }).first.flatMap(PropertyKind.init)
    }

    /// The kind to show a property as. A value keeps its own kind unless it is the same as the one chosen.
    func kind(of property: Property) -> PropertyKind {
        if property.value == .empty { return usual(property.name) ?? .text }
        if let chosen = Self.chosen(property.name, in: folder), chosen.converted(property.value) == property.value { return chosen }
        return PropertyKind(property.value)
    }
}
