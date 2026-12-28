import AppKit

/// New notes, and the templates they can start from.
extension MainWindowController {
    /// The notes in the templates folder, by name.
    static func templates(_ paths: [String]) -> [String] {
        let folder = FolderSettings.current.templates.lowercased() + "/"
        return paths.filter { $0.lowercased().hasPrefix(folder) }.sorted { FolderMap.name($0).localizedStandardCompare(FolderMap.name($1)) == .orderedAscending }
    }

    // MARK: Commands

    @objc func newNoteFromTemplate(_ sender: Any?) { askForNote(in: currentFolder, fromTemplate: true) }

    /// Lists only templates in the / menu.
    @objc func insertTemplate(_ sender: Any?) {
        guard editor.note != nil else { return }
        guard tabs.finder?.templates().isEmpty == false else { return explainTemplates() }
        content.focus()
        editor.slash.onlyTemplates = true
        editor.textView.openSlashMenu(sender)
    }

    /// Makes a template of what is selected, or of the whole note.
    @objc func saveAsTemplate(_ sender: Any?) {
        guard let note = editor.note else { return }
        let text = editor.textView.string as NSString, selected = editor.textView.selectedRange(), isPart = selected.length > 0
        let new = isPart ? text.substring(with: selected) : text as String
        ask("Save \(isPart ? "the selection" : "this note") as a template", "Save", isPart ? "" : note.deletingPathExtension().lastPathComponent) { [weak self] in self?.saveTemplate($0, new) }
    }

    func saveTemplate(_ name: String, _ text: String) {
        attempt {
            guard let finder = tabs.finder else { return }
            let folder = try finder.makeFolder(FolderSettings.current.templates.split(separator: "/").map(String.init))
            var name = try NoteIO.validName(name)
            if FileKind(ext: (name as NSString).pathExtension) != .note { name += ".md" }
            do { try Data(text.utf8).write(to: folder.appendingPathComponent(name), options: .withoutOverwriting) } catch CocoaError.fileWriteFileExists { throw NoteError.exists }
        }
        filesChanged()
    }

    private func explainTemplates() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "There are no templates yet"
        alert.informativeText = "Notes in the folder “\(FolderSettings.current.templates)” are templates. Save as Template… in the Insert menu makes one from a note, or from what is selected in it."
        alert.beginSheetModal(for: window)
    }

    // MARK: New notes

    func askForNote(in folder: URL?, fromTemplate: Bool = false) {
        guard let window, let finder = tabs.finder, let folder else { return }
        let here = folder.path == finder.root.path ? "" : String(folder.path.dropFirst(finder.root.path.count + 1))
        var folders = Set(["", here])
        for path in indexer?.index.paths ?? [] {
            var folder = FolderMap.folder(path)
            while !folder.isEmpty, folders.insert(folder).inserted { folder = FolderMap.folder(folder) }
        }
        let sheet = NewNoteSheet(folders: folders.sorted { $0.localizedStandardCompare($1) == .orderedAscending }, in: here, templates: finder.templates(), choosing: fromTemplate)
        sheet.show(in: window) { [weak self] in self?.makeNote($0) }
    }

    /// Makes the note and opens it. One of that name which is there already is only opened.
    func makeNote(_ choice: NewNoteSheet.Choice) {
        attempt {
            guard let finder = tabs.finder, let folder = choice.folder.isEmpty ? finder.root : finder.folder(at: choice.folder) else { throw NoteError.missing }
            var name = try choice.name.isEmpty ? NoteIO.freeURL(in: folder, base: "Untitled", ext: "md").lastPathComponent : NoteIO.validName(choice.name)
            if FileKind(ext: (name as NSString).pathExtension) != .note { name += ".md" }
            let file = folder.appendingPathComponent(name, isDirectory: false)
            if FileManager.default.fileExists(atPath: file.path) { return show(file) }
            let template: String
            switch choice.source {
            case .none: template = ""
            case .builtIn(let n): template = Template.builtIn[n].text
            case .note(let path):
                guard let text = text(of: path) else { throw NoteError.missing }
                template = text
            }
            let (text, caret) = Template.placed(Template.filled(template, title: file.deletingPathExtension().lastPathComponent))
            try Data(text.utf8).write(to: file, options: .withoutOverwriting)
            show(file)
            if let caret, editor.note == file { editor.textView.setSelectedRange(NSRange(location: caret, length: 0)) }
        }
    }
}

extension EditorController {
    /// Puts a template in place of `range`, on lines of its own. Its properties join the note's.
    func insertTemplate(_ path: String, at range: NSRange) {
        guard let raw = finder?.read(path), let note else { return NSSound.beep() }
        let (new, body) = Template.split(Template.filled(raw, title: note.deletingPathExtension().lastPathComponent))
        let text = textView.string as NSString
        var line = NSRange(), end = 0
        text.getLineStart(&line.location, end: nil, contentsEnd: &end, for: NSRange(location: range.location, length: 0))
        line.length = end - line.location
        let trimmed = String(body.reversed().drop(while: \.isNewline).reversed())
        let placed = SlashMenu.applied(.block(trimmed), to: text.substring(with: line), from: range.location - line.location, to: NSMaxRange(range) - line.location)
        textView.breakUndoCoalescing()
        textView.replace(line, with: placed.line)
        textView.setSelectedRange(NSRange(location: line.location + placed.caret, length: 0))
        if let new { properties.add(new) }
        textView.scrollRangeToVisible(textView.selectedRange())
    }
}
