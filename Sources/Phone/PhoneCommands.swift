import UIKit

/// Something Ragstone can do on a phone. The Drawbridge lists them, as it does on a Mac.
struct Command {
    /// The Mac's name for it, if it has one.
    let id: String
    let title: String
    var aliases: [String] = []
    var isHidden = false
    /// Whether it needs a note to be open.
    var needsNote = false
    let run: (Home) -> Void

    init(_ id: String, _ title: String, _ aliases: String..., needsNote: Bool = false, run: @escaping (Home) -> Void) {
        (self.id, self.title, self.aliases, self.needsNote, self.run) = (id, title, aliases, needsNote, run)
    }
}

enum CommandList {
    struct Menu { let title: String; let groups: [[Command]] }

    static let all: [Command] = menus.flatMap { $0.groups.flatMap { $0 } }

    static let menus: [Menu] = [
        Menu(title: "File", groups: [[
            Command("app:new-note", "New Note…", "New file") { $0.newNote() },
            Command("tasks:add-task", "New Task", "Add task", "To do") { $0.openDrawbridge(typing: DrawbridgeMode.newTask.rawValue) },
            Command("app:rename-note", "Rename…", "Change name", needsNote: true) { home in home.shown.flatMap(home.path).map { home.perform(.rename, $0) } },
            Command("app:toggle-pin-note", "Pin or Unpin in Coffer", needsNote: true) { home in home.shown.flatMap(home.path).map(home.pins.toggle) },
            Command("app:close-tab", "Close Tab", needsNote: true) { home in home.shown.map(home.close) },
            Command("app:switch-coffer", "Switch Coffer…", "Change folder", "Recent Coffers") { $0.switchCoffer() },
            Command("app:new-coffer", "New Coffer…", "Make a folder of notes") { $0.newCoffer() },
            Command("app:choose-folder", "Open Folder as Coffer…", "Choose folder") { $0.chooseFolder() },
        ]]),
        Menu(title: "Go", groups: [[
            Command("daily:today", "Today’s Note", "Daily note", "Journal") { $0.open(.today()) },
            Command("daily:tomorrow", "Tomorrow’s Note") { $0.open(.today() + 1) },
            Command("tasks:open", "Show Tasks", "To do") { $0.openDrawbridge(on: .tasks) },
            Command("app:tabs", "Open Tabs") { $0.showTabs() },
        ]]),
        Menu(title: "Edit", groups: [[
            Command("editor:find", "Find in Note…", "Search", needsNote: true) { $0.notePage?.text.findInteraction?.presentFindNavigator(showingReplace: false) },
            Command("editor:add-property", "Add Property…", "Properties", "YAML", "Front matter", "Metadata", needsNote: true) { $0.notePage?.addProperty() },
            Command("editor:undo", "Undo", needsNote: true) { $0.notePage?.text.undoManager?.undo() },
            Command("editor:redo", "Redo", needsNote: true) { $0.notePage?.text.undoManager?.redo() },
        ]]),
        Menu(title: "Ragstone", groups: [[Command("app:settings", "Settings…", "Preferences", "Options", "Theme") { $0.showSettings() }]]),
    ]

    static func available(in home: Home) -> [Command] { all.filter { !$0.needsNote || home.shown != nil } }
}

/// A phone has no shortcuts to change.
struct ShortcutStore {
    static let shared = ShortcutStore()
    func shortcut(for command: Command) -> Shortcut? { nil }
}

extension Home {
    /// What the button at the end of the top bar shows.
    func menu() -> [UIMenuElement] {
        func item(_ id: String, _ symbol: String) -> UIAction? {
            guard let command = CommandList.available(in: self).first(where: { $0.id == id }) else { return nil }
            return UIAction(title: command.title, image: UIImage(systemName: symbol)) { [weak self] _ in self.map(command.run) }
        }
        let isPinned = shown.flatMap(path).map(pins.paths.contains) ?? false
        let pin = shown == nil ? nil : UIAction(title: isPinned ? "Unpin" : "Pin", image: UIImage(systemName: isPinned ? "pin.slash" : "pin")) { [weak self] _ in
            if let self, let path = self.shown.flatMap(self.path) { self.pins.toggle(path) }
        }
        let trash = shown.flatMap(path).map { path in
            UIAction(title: "Delete…", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in self?.perform(.trash, path) }
        }
        let find = notePage == nil ? nil : item("editor:find", "magnifyingglass"), property = notePage == nil ? nil : item("editor:add-property", "list.bullet.rectangle")
        return [
            UIMenu(options: .displayInline, children: [item("app:new-note", "square.and.pencil"), item("daily:today", "calendar")].compactMap { $0 }),
            UIMenu(options: .displayInline, children: [find, property, item("app:rename-note", "pencil"), pin, trash, item("app:close-tab", "xmark")].compactMap { $0 }),
            UIMenu(options: .displayInline, children: [item("app:switch-coffer", "house"), item("app:settings", "gearshape")].compactMap { $0 }),
        ]
    }

    func showSettings() {
        view.endEditing(true)
        front.present(UINavigationController(rootViewController: SettingsList()), animated: UIView.areAnimationsEnabled)
    }
}
