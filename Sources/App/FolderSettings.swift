import Foundation

/// What is set for each notes folder: where its templates and its notes for days are. Kept in the app's own container.
struct FolderSettings: Codable, Equatable {
    private static let key = "folderSettings"
    private(set) static var folder = ""
    private(set) static var current = FolderSettings()

    var templates = Template.folder
    var daily = DailyStyle()

    static func use(folder path: String) {
        folder = path
        let saved = Session.defaults.dictionary(forKey: key)?[path] as? Data
        current = saved.flatMap { try? JSONDecoder().decode(FolderSettings.self, from: $0) } ?? FolderSettings()
        DailyNote.style = current.daily
    }

    static func change(_ work: (inout FolderSettings) -> Void) {
        var new = current
        work(&new)
        guard new != current, !folder.isEmpty else { return }
        var all = Session.defaults.dictionary(forKey: key) ?? [:]
        all[folder] = try? JSONEncoder().encode(new)
        Session.defaults.set(all, forKey: key)
        current = new
        DailyNote.style = new.daily
        NotificationCenter.default.post(name: PlannerSettings.changed, object: nil)
    }

    /// Follows the folders and the template if they are renamed or moved.
    static func apply(_ move: Move) {
        change {
            $0.templates = move.after($0.templates)
            $0.daily.folder = move.after($0.daily.folder)
            $0.daily.template = move.after($0.daily.template)
        }
    }

    /// A folder as it was typed, without slashes at its ends. Nil if it can't be one.
    static func folder(_ typed: String) -> String? {
        let parts = typed.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")).split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
        return parts.allSatisfy { (try? NoteIO.validName($0)) != nil } ? parts.joined(separator: "/") : nil
    }
}
