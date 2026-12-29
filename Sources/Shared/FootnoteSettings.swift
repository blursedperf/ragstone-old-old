import Foundation

/// How footnotes are written and kept in order. Kept in the app's own container.
struct FootnoteSettings: Codable, Equatable {
    private static let key = "footnotes"

    /// Written in a strip below the note, so that the sentence stays in sight. If not, at the bottom of the note.
    var usesStrip = true
    /// Return after the last full stop, and Escape anywhere in one, go back to the sentence.
    var goesBack = true
    var closesStrip = true
    /// These change notes that are checked against the AGLC, and no others, unless a command is used.
    var renumbers = true, follows = true, tidiesOnLeaving = true
    var convertsInline = false
    var isCounted = true

    var tidying: FootnoteTidy.Options { .init(renumbers: renumbers, convertsInline: convertsInline) }

    static var current: FootnoteSettings {
        get {
            // What has been added since they were saved is as it starts out.
            guard let data = Session.defaults.data(forKey: key), let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let start = try? JSONEncoder().encode(FootnoteSettings()), let all = try? JSONSerialization.jsonObject(with: start) as? [String: Any],
                  let both = try? JSONSerialization.data(withJSONObject: all.merging(saved) { $1 }) else { return FootnoteSettings() }
            return (try? JSONDecoder().decode(FootnoteSettings.self, from: both)) ?? FootnoteSettings()
        }
        set {
            Session.defaults.set(try? JSONEncoder().encode(newValue), forKey: key)
            NotificationCenter.default.post(name: CiteSettings.changed, object: nil)
        }
    }
}
