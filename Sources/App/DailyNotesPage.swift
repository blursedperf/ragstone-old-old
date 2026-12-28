import AppKit

/// Settings for the notes for days, which are kept for each notes folder.
final class DailyNotesPage: SettingsPage {
    private let main: () -> MainWindowController?

    init(_ main: @escaping () -> MainWindowController?) {
        self.main = main
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    override func addRows() {
        let style = FolderSettings.current.daily
        add("Folder", field(style.folder, "Top of the notes folder") { [weak self] in
            guard let folder = FolderSettings.folder($0) else { return false }
            return self?.change { $0.folder = folder } ?? false
        }, about: "Notes already made stay where they are.")
        add("Name", field(style.format, "YYYY-MM-DD") { [weak self] in
            let format = $0.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            guard format.isEmpty || DailyStyle.isUsable(format) else { return false }
            return self?.change { $0.format = format.isEmpty ? DailyStyle().format : format } ?? false
        }, about: "Today’s is \(DailyNote.path(.today())). It needs a year (YYYY), month (MM, MMM or MMMM) and day (DD or D), and can have folders, as in YYYY/MM/YYYY-MM-DD.")
        let found = main()?.tabs.finder?.templates() ?? [], paths = [""] + found + (style.template.isEmpty || found.contains(style.template) ? [] : [style.template])
        add("Template", popUp(paths.map { $0.isEmpty ? "Ragstone’s own" : ($0 as NSString).deletingPathExtension }, paths.firstIndex(of: style.template)) { [weak self] n in _ = self?.change { $0.template = paths[n] } },
            about: "Notes in the folder “\(FolderSettings.current.templates)”. {{day}}, {{yesterday}} and {{tomorrow}} are filled in as well.")
        for (name, path) in [("Schedule heading", \DailyStyle.schedule), ("Tasks heading", \.tasks), ("Notes heading", \.notes)] {
            add(name, field(style[keyPath: path], DailyStyle()[keyPath: path]) { [weak self] in
                guard let heading = Self.heading($0) else { return false }
                return self?.change { $0[keyPath: path] = heading.isEmpty ? DailyStyle()[keyPath: path] : heading } ?? false
            }, about: path == \.notes ? "The planner puts things under these headings, and reads them from there." : "")
        }
    }

    /// As typed, with ## if it has no marks.
    static func heading(_ typed: String) -> String? {
        let typed = typed.trimmingCharacters(in: .whitespaces), name = typed.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces), level = typed.prefix { $0 == "#" }.count
        guard !typed.isEmpty else { return "" }
        return name.isEmpty || level > 6 ? nil : String(repeating: "#", count: level == 0 ? 2 : level) + " " + name
    }

    /// False if two headings would be the same.
    private func change(_ work: (inout DailyStyle) -> Void) -> Bool {
        var style = FolderSettings.current.daily
        work(&style)
        let names = [style.schedule, style.tasks, style.notes].map { $0.drop { "# ".contains($0) }.lowercased() }
        guard Set(names).count == 3 else { return false }
        FolderSettings.change { $0.daily = style }
        // Once the field is done with.
        DispatchQueue.main.async { [weak self] in self?.fill() }
        return true
    }
}
