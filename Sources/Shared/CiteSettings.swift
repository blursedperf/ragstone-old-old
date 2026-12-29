import Foundation

/// Which notes are checked against the AGLC, and how. Kept in the app's own container.
struct CiteSettings: Codable, Equatable {
    /// A note is always checked, or never, if its "aglc" property says so.
    enum Scope: String, Codable, CaseIterable {
        case off, marked, all
        var title: String { ["Off", "Notes with “aglc” ticked", "All notes"][Self.allCases.firstIndex(of: self)!] }
    }

    static let property = "aglc", changed = Notification.Name("CiteSettingsChanged")
    private static let key = "citations"

    var scope = Scope.marked
    var underlines = true
    /// Lesser points too, such as what may be the start of a citation.
    var showsInfo = true
    /// Rules that are not looked for, by their names.
    var off: Set<String> = []

    static var current: CiteSettings {
        get { (Session.defaults.data(forKey: key)).flatMap { try? JSONDecoder().decode(CiteSettings.self, from: $0) } ?? CiteSettings() }
        set {
            guard newValue != current else { return }
            Session.defaults.set(try? JSONEncoder().encode(newValue), forKey: key)
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    /// Whether a note with these properties is checked.
    func covers(_ properties: PropertyBlock?) -> Bool {
        guard scope != .off else { return false }
        switch properties?.entry(Self.property)?.property.value.typed.trimmed.lowercased() {
        case "true", "yes", "on", "1": return true
        case "false", "no", "off", "0": return false
        default: return scope == .all
        }
    }
}
