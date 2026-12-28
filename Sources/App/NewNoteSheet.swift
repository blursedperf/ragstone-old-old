import AppKit

/// Asks for a new note's name, folder and template, as Reedlight does. Return makes it.
final class NewNoteSheet {
    struct Choice: Equatable {
        enum Source: Equatable { case none, note(String), builtIn(Int) }
        var name = "", folder = "", source = Source.none
    }

    let dialog: Dialog
    private let name = PlannerField("name", "Untitled", label: "Name") { _ in }, folder: DropDown, template: DropDown
    private let folders: [String], sources: [Choice.Source]

    /// `folders` and `templates` are paths from the top of the notes folder, which is "".
    init(folders: [String], in chosen: String, templates: [String], choosing first: Bool, title: String? = nil) {
        self.folders = folders
        sources = [.none] + templates.map { .note($0) } + Template.builtIn.indices.map { .builtIn($0) }
        folder = DropDown("folder", folders.map { $0.isEmpty ? "Top folder" : $0 }, chosen: folders.firstIndex(of: chosen) ?? 0)
        template = DropDown("template", ["None"] + templates.map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension } + Template.builtIn.map { $0.name + " (built in)" }, chosen: first ? 1 : 0)
        dialog = Dialog(title ?? (first ? "New note from a template" : "New note"), rows: [.init(name: "Name", control: PlannerFieldBox(name)), .init(name: "Folder", control: folder), .init(name: "Template", control: template)],
                        buttons: [("Make", .prominent), ("Cancel", .plain)])
        if first { dialog.window.initialFirstResponder = template }
    }

    var choice: Choice { Choice(name: name.stringValue.trimmingCharacters(in: .whitespaces), folder: folders[folder.chosen], source: sources[template.chosen]) }

    func show(in window: NSWindow, _ done: @escaping (Choice) -> Void) { dialog.show(over: window) { if $0 == 0 { done(self.choice) } } }
}
