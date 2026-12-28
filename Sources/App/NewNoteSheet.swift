import AppKit

/// Asks for a new note's name, folder and template, as Reedlight does. Return makes it.
final class NewNoteSheet {
    struct Choice: Equatable {
        enum Source: Equatable { case none, note(String), builtIn(Int) }
        var name = "", folder = "", source = Source.none
    }

    let alert = NSAlert()
    let name = NSTextField(string: ""), folder = NSPopUpButton(), template = NSPopUpButton()
    private let folders: [String], sources: [Choice.Source]

    /// `folders` and `templates` are paths from the top of the notes folder, which is "".
    init(folders: [String], in chosen: String, templates: [String], choosing first: Bool) {
        self.folders = folders
        sources = [.none] + templates.map { .note($0) } + Template.builtIn.indices.map { .builtIn($0) }
        alert.messageText = first ? "New note from a template" : "New note"
        alert.addButton(withTitle: "Make")
        alert.addButton(withTitle: "Cancel")
        name.placeholderString = "Untitled"
        name.setAccessibilityLabel("Name")
        for path in folders { folder.menu?.addItem(NSMenuItem(title: path.isEmpty ? "Top folder" : path, action: nil, keyEquivalent: "")) }
        folder.selectItem(at: folders.firstIndex(of: chosen) ?? 0)
        template.menu?.addItem(NSMenuItem(title: "None", action: nil, keyEquivalent: ""))
        for path in templates { template.menu?.addItem(NSMenuItem(title: ((path as NSString).lastPathComponent as NSString).deletingPathExtension, action: nil, keyEquivalent: "")) }
        for item in Template.builtIn { template.menu?.addItem(NSMenuItem(title: item.name + " (built in)", action: nil, keyEquivalent: "")) }
        template.selectItem(at: first ? 1 : 0)

        let rows: [(String, NSView)] = [("Name:", name), ("In:", folder), ("Template:", template)]
        let grid = NSGridView(views: rows.map { [NSTextField(labelWithString: $0.0), $0.1] })
        grid.rowSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        for row in 0..<3 { grid.row(at: row).rowAlignment = .firstBaseline }
        for control in [name, folder, template] as [NSView] { control.widthAnchor.constraint(equalToConstant: 220).isActive = true }
        grid.frame.size = grid.fittingSize
        alert.accessoryView = grid
        alert.window.initialFirstResponder = first ? template : name
    }

    var choice: Choice {
        Choice(name: name.stringValue.trimmingCharacters(in: .whitespaces), folder: folders[max(0, folder.indexOfSelectedItem)], source: sources[max(0, template.indexOfSelectedItem)])
    }

    func show(in window: NSWindow, _ done: @escaping (Choice) -> Void) {
        alert.beginSheetModal(for: window) { if $0 == .alertFirstButtonReturn { done(self.choice) } }
    }
}
