import Foundation

/// One row of results in the Drawbridge.
struct DrawbridgeResult {
    enum Action {
        /// By path from the notes folder.
        case open(String, line: Int?)
        case showFolder(String)
        case show(DrawbridgeList)
        /// Opens or closes a folder.
        case fold(String)
        case create(String)
        /// Puts the caret at the end of a task.
        case openTask(TaskItem)
        case change(TaskItem, TaskChange)
        case addTask(String, due: Day?)
        case useTaskView(TaskView)
        /// Goes to a day's note, which is made if need be.
        case openDay(Day)
        /// Shows a day in the planner.
        case openPlanner(Day)
        /// Shows another day on the Daily slab.
        case chooseDay(Day)
        case addToDay(String, Day)
        case carryOver(to: Day)
        case moveTask(TaskItem, to: Day)
        case file(FileAction, String)
        /// Moves a file or folder into a folder.
        case moveFile(String, to: String)
        /// Makes a database of the notes with a property.
        case groupBy(String)
        case run(Command)
        case useTheme(String)
        /// Coffers, by where they are.
        case openCoffer(String), forgetCoffer(String), newCoffer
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
    var indent = 0
    /// For a folder.
    var isOpen: Bool?
    var iconColor = ThemeColor.secondary
    /// Set if the row is a file or folder, which can be renamed and so on.
    var path: String?
    /// Set if the row is a property.
    var property: String?
    /// Set if the row is a Coffer other than the open one.
    var coffer: String?
    /// What Tab and the other mouse button show.
    var more: DrawbridgeList? { path.map(DrawbridgeList.file) ?? coffer.map(DrawbridgeList.coffer) ?? property.map(DrawbridgeList.property) }
    /// Set if the row is a task, whose icon is its box.
    var task: TaskItem?
    /// Set if the row is a week to choose a day from.
    var strip: DayStrip?
    /// Drawn as a button.
    var isButton = false
    /// Drawn with a line through it.
    var isStruck = false
}

/// A list opened from a result, in its place. Escape goes back.
enum DrawbridgeList: Equatable { case tag(String), linksTo(String), linksFrom(String), task(TaskItem), dueDates(TaskItem), taskView, file(String), moveFile(String), property(String), coffers, coffer(String) }

/// Something done to a file or folder. New things go inside a folder, or beside a file.
enum FileAction { case newNote, newFolder, rename, pin, showInFinder, trash }

struct DrawbridgeGroup {
    /// Empty if the group needs no name.
    var title: String
    var results: [DrawbridgeResult]
    /// How many there are, if not all are shown.
    var total: Int?
    var showsCount = false

    var heading: String { showsCount ? "\(title)  \(total ?? results.count)" : title }
}

/// The character that picks what to search.
enum DrawbridgeMode: String, CaseIterable {
    case all = "", commands = ">", newNote = "+", newTask = "!", tags = "#", headings = "/", shortcuts = "?"

    var title: String {
        switch self {
        case .all: "All"
        case .commands: "Commands"
        case .newNote: "New note"
        case .newTask: "New task"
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
