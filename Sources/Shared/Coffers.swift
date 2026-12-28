import Foundation

/// A folder of notes that has been open on this device.
struct Coffer: Codable, Equatable {
    /// How it is found again.
    enum Link: Codable, Equatable {
        /// Permission for a folder that was chosen.
        case bookmark(Data)
        /// By name, in the folder the phone's app keeps for itself, whose full path can change.
        case onPhone(String)
        /// By name, in the phone app's own folder in iCloud Drive.
        case inCloud(String)
    }

    var name: String
    /// Where it is, in words, such as "iCloud Drive/Law". No two have the same.
    var place: String
    var link: Link
}

/// The Coffers this device knows, the last one opened first. Only where they are is kept, in the app's own container.
enum Coffers {
    private static let key = "coffers", limit = 20
    private static var defaults: UserDefaults { Session.defaults }

    static var all: [Coffer] { (defaults.data(forKey: key)).flatMap { try? JSONDecoder().decode([Coffer].self, from: $0) } ?? [] }

    /// Puts one first, in place of any that was there under the same place.
    static func opened(_ coffer: Coffer) { save([coffer] + all.filter { $0.place != coffer.place }) }

    /// Adds ones that were found, after those that have been opened.
    static func found(_ new: [Coffer]) {
        let known = Set(all.map(\.place)), added = new.filter { !known.contains($0.place) }
        if !added.isEmpty { save(all + added) }
    }

    /// The folder itself is left alone.
    static func forget(_ place: String) { save(all.filter { $0.place != place }) }

    private static func save(_ list: [Coffer]) { defaults.set(try? JSONEncoder().encode(Array(list.prefix(limit))), forKey: key) }

    /// A folder's path as people know it.
    static func words(_ path: String, home: String, phone: String = "") -> String {
        for (start, name) in [("/Mobile Documents/com~apple~CloudDocs", "iCloud Drive"), ("/Mobile Documents/iCloud~io~github~blursedperf~ragstone/Documents", "iCloud Drive/Ragstone")] {
            if let hit = path.range(of: start), hit.upperBound == path.endIndex || path[hit.upperBound] == "/" { return name + path[hit.upperBound...] }
        }
        if !phone.isEmpty, path.hasPrefix(phone + "/") { return "On My iPhone/Ragstone" + path.dropFirst(phone.count) }
        if !home.isEmpty, path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }
}

/// The list to switch from.
extension DrawbridgeSearch {
    func coffers() -> [DrawbridgeGroup] {
        let all = Coffers.all.map { coffer in
            let isOpen = coffer.place == place
            var row = DrawbridgeResult(title: coffer.name, detail: coffer.place, icon: isOpen ? "checkmark" : "house", action: isOpen ? .none : .openCoffer(coffer.place))
            row.iconColor = isOpen ? .accent : .secondary
            if !isOpen { row.coffer = coffer.place }
            return row
        }
        return [
            DrawbridgeGroup(title: "Coffers", results: all),
            DrawbridgeGroup(title: "", results: [
                DrawbridgeResult(title: "New Coffer…", icon: "plus", action: .newCoffer),
                DrawbridgeResult(title: "Open a Folder as a Coffer…", icon: "folder", action: .run(CommandList.all.first { $0.id == "app:choose-folder" }!)),
            ]),
        ].filter { !$0.results.isEmpty }
    }

    func actions(forCoffer place: String) -> DrawbridgeGroup {
        DrawbridgeGroup(title: FolderMap.name(place), results: [
            DrawbridgeResult(title: "Open", icon: "house", action: .openCoffer(place)),
            DrawbridgeResult(title: "Remove from This List", detail: "Its folder and notes stay where they are", icon: "minus.circle", action: .forgetCoffer(place)),
        ])
    }
}
