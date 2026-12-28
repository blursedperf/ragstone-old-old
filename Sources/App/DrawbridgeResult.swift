import AppKit

/// One row of results in the Drawbridge.
struct DrawbridgeResult {
    enum Action {
        /// By path from the notes folder.
        case open(String, line: Int?)
        case showFolder(String)
        case showTag(String)
        case create(String)
        case run(Command)
        case useTheme(String)
        /// Puts this in the search box.
        case type(String)
        /// Shows every result in a group.
        case showAll(String)
        /// Only there to be read.
        case none
    }

    var title: String
    var detail = ""
    /// A line of the note, shown below its title.
    var excerpt: Excerpt?
    /// The name of a system symbol.
    var icon: String
    /// A shortcut, shown as a key.
    var keys = ""
    var action: Action
    /// What Shift-Return puts in the note.
    var insert: String?
}

struct DrawbridgeGroup {
    var title: String
    var results: [DrawbridgeResult]
    /// How many there are, when not all are shown.
    var total: Int
}

/// The character that picks what to search.
enum DrawbridgeMode: String, CaseIterable {
    case all = "", commands = ">", newNote = "+", tags = "#", headings = "/", shortcuts = "?"

    var title: String {
        switch self {
        case .all: "All"
        case .commands: "Commands"
        case .newNote: "New note"
        case .tags: "Tags and folders"
        case .headings: "Headings here"
        case .shortcuts: "Shortcuts"
        }
    }

    /// Splits ">bold" into its mode and "bold".
    static func parse(_ typed: String) -> (DrawbridgeMode, String) {
        let mode = typed.first.flatMap { DrawbridgeMode(rawValue: String($0)) } ?? .all
        return (mode, typed.dropFirst(mode.rawValue.count).trimmingCharacters(in: .whitespaces))
    }
}
