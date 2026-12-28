import Foundation

/// The files pinned in each folder, kept inside the app's own container.
final class Pins {
    private static let key = "pins"
    private static let limit = 200
    private let defaults: UserDefaults
    private var folder = ""
    /// Paths from the notes folder, in the order they were pinned.
    private(set) var paths: [String] = []

    init(_ defaults: UserDefaults) { self.defaults = defaults }

    func use(folder path: String) {
        folder = path
        paths = (defaults.dictionary(forKey: Self.key)?[path] as? [String] ?? []).prefix(Self.limit).map { $0 }
    }

    func toggle(_ path: String) {
        if let at = paths.firstIndex(of: path) { paths.remove(at: at) } else { paths = (paths + [path]).suffix(Self.limit) }
        save()
    }

    func apply(_ move: Move) {
        let now = paths.map(move.after)
        guard now != paths else { return }
        paths = now
        save()
    }

    private func save() {
        var all = defaults.dictionary(forKey: Self.key) ?? [:]
        all[folder] = paths.isEmpty ? nil : paths
        defaults.set(all, forKey: Self.key)
    }
}
