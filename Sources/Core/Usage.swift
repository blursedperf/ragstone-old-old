import Foundation

/// How often and how lately each note was opened and each command run, to put likely ones first.
/// Only names and counts are kept, inside the app's own container.
final class Usage {
    private struct Entry { var count: Int; var last: Date }
    enum Kind: String { case note, command }

    private static let key = "usage"
    private static let limit = 500
    private let defaults: UserDefaults
    private var folder = ""
    private var entries: [Kind: [String: Entry]] = [:]
    /// The notes of the other folders, as they are saved.
    private var others: [String: [String: [Double]]] = [:]

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        guard let saved = defaults.dictionary(forKey: Self.key) else { return }
        folder = saved["folder"] as? String ?? ""
        others = saved["others"] as? [String: [String: [Double]]] ?? [:]
        for kind in [Kind.note, .command] { entries[kind] = Self.read(saved[kind.rawValue] as? [String: [Double]] ?? [:]) }
    }

    private static func read(_ list: [String: [Double]]) -> [String: Entry] {
        list.compactMapValues { v in
            guard v.count == 2, v[0] >= 1, v[0] < 1e9, v[1].isFinite else { return nil }
            return Entry(count: Int(v[0]), last: Date(timeIntervalSinceReferenceDate: v[1]))
        }
    }

    private static func written(_ list: [String: Entry]) -> [String: [Double]] { list.mapValues { [Double($0.count), $0.last.timeIntervalSinceReferenceDate] } }

    /// Puts the last folder's notes away, and takes out this one's.
    func use(folder path: String) {
        guard path != folder else { return }
        if !folder.isEmpty { others[folder] = Self.written(entries[.note] ?? [:]) }
        folder = path
        entries[.note] = Self.read(others.removeValue(forKey: path) ?? [:])
        save()
    }

    /// Forgets which notes were opened in a folder.
    func forget(folder path: String) {
        others[path] = nil
        if path == folder { entries[.note] = [:] }
        save()
    }

    func record(_ kind: Kind, _ name: String, now: Date = Date()) {
        var list = entries[kind] ?? [:]
        list[name] = Entry(count: (list[name]?.count ?? 0) + 1, last: now)
        if list.count > Self.limit, let least = list.min(by: { Self.score($0.value, now) < Self.score($1.value, now) }) { list[least.key] = nil }
        entries[kind] = list
        save()
    }

    /// More uses count for more, by less each time, and fade by half every week.
    func score(_ kind: Kind, _ name: String, now: Date = Date()) -> Double {
        entries[kind]?[name].map { Self.score($0, now) } ?? 0
    }

    private static func score(_ entry: Entry, _ now: Date) -> Double {
        let days = max(0, now.timeIntervalSince(entry.last)) / 86_400
        return 5 * log2(1 + Double(entry.count)) * pow(0.5, days / 7)
    }

    /// Latest first.
    func recent(_ kind: Kind) -> [String] {
        (entries[kind] ?? [:]).sorted { ($0.value.last, $1.key) > ($1.value.last, $0.key) }.map(\.key)
    }

    func apply(_ move: Move) {
        entries[.note] = Dictionary((entries[.note] ?? [:]).map { (move.after($0.key), $0.value) }, uniquingKeysWith: { a, _ in a })
        save()
    }

    private func save() {
        var saved: [String: Any] = ["folder": folder, "others": others]
        for (kind, list) in entries { saved[kind.rawValue] = Self.written(list) }
        defaults.set(saved, forKey: Self.key)
    }
}
