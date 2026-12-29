import AppKit

/// Something Ragstone can do. The menu bar and the list of shortcuts are both made from these.
struct Command {
    /// Stays the same for good, because saved shortcuts refer to it. Reedlight's name for it, if it has one.
    let id: String
    let title: String
    let action: Selector
    /// The shortcut it has until someone changes it.
    let shortcut: Shortcut?
    /// Tells apart commands that share an action.
    var tag = 0
    /// Its shortcut is the same in every Mac app, so it stays.
    var isFixed = false
    /// Works, but is left out of the menus.
    var isHidden = false
    /// Other words people look for it by.
    var aliases: [String] = []

    init(_ id: String, _ title: String, _ action: Selector, _ shortcut: Shortcut? = nil, tag: Int = 0, fixed: Bool = false, hidden: Bool = false, aliases: [String] = []) {
        (self.id, self.title, self.action, self.shortcut) = (id, title, action, shortcut)
        (self.tag, isFixed, isHidden, self.aliases) = (tag, fixed, hidden, aliases)
    }
}

/// Every command, in the order of the menu bar.
enum CommandList {
    struct Menu {
        let title: String
        /// Lines separate the groups.
        let groups: [[Command]]
    }

    static let all: [Command] = menus.flatMap { $0.groups.flatMap { $0 } }

    // No Services submenu: it exists to hand text to other apps.
    static let menus: [Menu] = [
        Menu(title: "Ragstone", groups: [
            [Command("app:about", "About Ragstone", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))],
            [Command("app:settings", "Settings…", #selector(AppDelegate.showSettings(_:)), Shortcut(","), fixed: true, aliases: ["Preferences", "Options"])],
            [Command("app:shortcuts", "Keyboard Shortcuts…", #selector(AppDelegate.showShortcuts(_:)), aliases: ["Hotkeys", "Change keys"]),
             Command("app:secure-input", "Secure Keyboard Entry", #selector(AppDelegate.toggleSecureInput(_:)))],
            [Command("app:hide", "Hide Ragstone", #selector(NSApplication.hide(_:)), Shortcut("h"), fixed: true),
             Command("app:hide-others", "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), Shortcut("h", [.command, .option]), fixed: true)],
            [Command("app:quit", "Quit Ragstone", #selector(NSApplication.terminate(_:)), Shortcut("q"), fixed: true)],
        ]),
        Menu(title: "File", groups: [
            [Command("app:new-note", "New Note…", #selector(MainWindowController.newNote(_:)), Shortcut("n"), aliases: ["New file"]),
             Command("templates:new-note", "New Note from Template…", #selector(MainWindowController.newNoteFromTemplate(_:)), aliases: ["Create note from template"]),
             Command("database:new", "New Database…", #selector(MainWindowController.newDatabase(_:)), aliases: ["Table of notes", "Base", "Properties table"]),
             Command("app:new-folder", "New Folder", #selector(MainWindowController.newFolder(_:)), Shortcut("n", [.command, .shift])),
             Command("tasks:add-task", "New Task", #selector(MainWindowController.addTask(_:)), aliases: ["Add task", "To do"]),
             Command("app:new-tab", "New Tab", #selector(MainWindowController.newTab(_:)), Shortcut("t"))],
            [Command("app:switch-coffer", "Switch Coffer…", #selector(MainWindowController.switchCoffer(_:)), Shortcut("o", [.command, .shift]), aliases: ["Change folder", "Recent Coffers"]),
             Command("app:new-coffer", "New Coffer…", #selector(MainWindowController.newCoffer(_:)), aliases: ["Make a folder of notes"]),
             Command("app:choose-folder", "Open Folder as Coffer…", #selector(MainWindowController.chooseFolder(_:)), Shortcut("o"), aliases: ["Choose folder", "Open folder"])],
            [Command("app:save", "Save", #selector(MainWindowController.saveNote(_:)), Shortcut("s")),
             Command("app:rename-note", "Rename…", #selector(MainWindowController.renameFile(_:)), aliases: ["Change name"]),
             Command("app:toggle-pin-note", "Pin or Unpin in Coffer", #selector(MainWindowController.togglePin(_:)))],
            [Command("app:close-tab", "Close Tab", #selector(MainWindowController.closeTab(_:)), Shortcut("w")),
             Command("app:close-other-tabs", "Close Other Tabs", #selector(MainWindowController.closeOtherTabs(_:)), aliases: ["Close others"]),
             Command("app:reopen-closed-tab", "Reopen Closed Tab", #selector(MainWindowController.reopenClosedTab(_:)), Shortcut("t", [.command, .shift])),
             Command("app:close-window", "Close Window", #selector(NSWindow.performClose(_:)), Shortcut("w", [.command, .shift]))],
        ]),
        Menu(title: "Edit", groups: [
            [Command("editor:undo", "Undo", Selector(("undo:")), Shortcut("z"), fixed: true),
             Command("editor:redo", "Redo", Selector(("redo:")), Shortcut("z", [.command, .shift]), fixed: true)],
            [Command("editor:cut", "Cut", #selector(NSText.cut(_:)), Shortcut("x"), fixed: true),
             Command("editor:copy", "Copy", #selector(NSText.copy(_:)), Shortcut("c"), fixed: true),
             Command("editor:paste", "Paste", #selector(NSText.paste(_:)), Shortcut("v"), fixed: true),
             Command("editor:select-all", "Select All", #selector(NSText.selectAll(_:)), Shortcut("a"), fixed: true)],
            [find("editor:find", "Find…", Shortcut("f"), .showFindPanel),
             find("editor:find-next", "Find Next", Shortcut("g"), .next),
             find("editor:find-previous", "Find Previous", Shortcut("g", [.command, .shift]), .previous)],
            [Command("editor:check-spelling", "Check Spelling While Typing", #selector(NSTextView.toggleContinuousSpellChecking(_:)))],
        ]),
        Menu(title: "Insert", groups: [
            [Command("editor:slash-menu", "Open the / Menu", #selector(EditorTextView.openSlashMenu(_:)), aliases: ["Insert", "Slash", "Callout", "Heading"]),
             Command("editor:add-property", "Add Property", #selector(EditorTextView.addProperty(_:)), Shortcut(";"), aliases: ["Properties", "YAML", "Front matter", "Metadata"]),
             Command("editor:embed-file", "Embed File…", #selector(MainWindowController.embedFile(_:)), Shortcut("e", [.command, .shift]), aliases: ["Insert PDF", "Insert audio", "Insert video", "Attach"])],
            [Command("templates:insert", "Insert Template…", #selector(MainWindowController.insertTemplate(_:)), aliases: ["Template", "Use a template"]),
             Command("templates:save", "Save as Template…", #selector(MainWindowController.saveAsTemplate(_:)), aliases: ["Make a template", "New template"])],
            [Command("footnotes:add", "Add Footnote", #selector(MainWindowController.addFootnote(_:)), Shortcut("f", [.command, .option]), aliases: ["Insert footnote", "Citation"]),
             Command("footnotes:jump", "Go Between Footnote and Text", #selector(MainWindowController.jumpFootnote(_:)), aliases: ["Return to reference", "Edit footnote"]),
             Command("footnotes:tidy", "Tidy Footnotes", #selector(MainWindowController.tidyFootnotes(_:)), aliases: ["Renumber footnotes", "Move footnotes to the bottom"]),
             Command("footnotes:close", "Close Footnotes", #selector(MainWindowController.closeFootnotes(_:)), aliases: ["Footnote strip", "Footnote pane"])],
            [Command("aglc-citations:toggle", "Check This Note Against AGLC4", #selector(MainWindowController.toggleCitations(_:)), aliases: ["Citations", "Turn AGLC4 on", "Turn AGLC4 off", "Legal citation"]),
             Command("aglc-citations:show-issues", "List AGLC4 Problems", #selector(MainWindowController.listCitations(_:)), aliases: ["Citations", "Footnote errors"]),
             Command("aglc-citations:fix-all", "Fix All AGLC4 Problems", #selector(MainWindowController.fixCitations(_:)), aliases: ["Citations", "Correct footnotes"])],
        ]),
        Menu(title: "Format", groups: [
            [Command("editor:toggle-bold", "Bold", #selector(EditorTextView.toggleBold(_:)), Shortcut("b")),
             Command("editor:toggle-italic", "Italic", #selector(EditorTextView.toggleItalic(_:)), Shortcut("i"))],
        ]),
        tables,
        Menu(title: "View", groups: [
            [Command("app:drawbridge", "Open or Close the Drawbridge", #selector(MainWindowController.toggleDrawbridge(_:)), Shortcut("j"), aliases: ["Search"]),
             Command("tasks:open", "Show Tasks", #selector(MainWindowController.showTasks(_:)), aliases: ["To do"])],
            DrawbridgePosition.allCases.map { Command("app:drawbridge-\($0.rawValue)", "Drawbridge: \($0.title)", #selector(MainWindowController.placeDrawbridge(_:)), tag: $0.tag, aliases: ["Dock", "Sidebar"]) },
            [Command("app:full-screen", "Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), Shortcut("f", [.command, .control]))],
        ]),
        Menu(title: "Day", groups: [
            [Command("daily-planner:open-planner", "Planner", #selector(MainWindowController.openPlanner(_:)), aliases: ["Calendar", "Week", "Schedule", "Timetable"]),
             Command("daily-planner:open-plank", "Show Daily", #selector(MainWindowController.showDaily(_:)))],
            [Command("daily-planner:open-today", "Today’s Note", #selector(MainWindowController.openDay(_:)), aliases: ["Daily note"]),
             Command("daily-planner:open-yesterday", "Yesterday’s Note", #selector(MainWindowController.openDay(_:)), tag: -1),
             Command("daily-planner:open-tomorrow", "Tomorrow’s Note", #selector(MainWindowController.openDay(_:)), tag: 1)],
            [Command("daily-planner:open-previous-daily", "Previous Day’s Note", #selector(MainWindowController.openNextDay(_:)), tag: -1),
             Command("daily-planner:open-next-daily", "Next Day’s Note", #selector(MainWindowController.openNextDay(_:)), tag: 1)],
            [Command("daily-planner:carry-over", "Carry Over Unfinished Tasks to Today", #selector(MainWindowController.carryOverToToday(_:)))],
        ]),
        panes,
        Menu(title: "Window", groups: [
            [Command("app:minimize", "Minimize", #selector(NSWindow.performMiniaturize(_:)), Shortcut("m"), fixed: true),
             Command("app:zoom", "Zoom", #selector(NSWindow.performZoom(_:)))],
            [Command("app:next-tab", "Show Next Tab", #selector(MainWindowController.nextTab(_:)), Shortcut("tab", .control)),
             Command("app:previous-tab", "Show Previous Tab", #selector(MainWindowController.previousTab(_:)), Shortcut("tab", [.control, .shift]))]
                + (1...9).map { n in
                    Command("app:tab-\(n)", "Show Tab \(n)", #selector(MainWindowController.selectTab(_:)), Shortcut("\(n)"), tag: n, fixed: true, hidden: true)
                },
        ]),
    ]

    private static func find(_ id: String, _ title: String, _ shortcut: Shortcut, _ action: NSFindPanelAction) -> Command {
        Command(id, title, #selector(NSTextView.performFindPanelAction(_:)), shortcut, tag: Int(action.rawValue))
    }
}
