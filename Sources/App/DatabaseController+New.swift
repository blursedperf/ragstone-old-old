import AppKit

/// New notes, made from a database.
extension DatabaseController {
    /// Asks for a note that these filters would show, with an empty property for each column.
    @objc func newNote() {
        finishTyping()
        closePanel()
        let tests = ([database.filters, current.filters].compactMap { $0 }).flatMap(\.needed).map { DatabaseTest($0, kind: testKind) }
        var (folder, properties) = DatabaseTest.start(tests, today: .today())
        for id in result?.columns ?? [] {
            if let name = Database.own(id), !properties.contains(where: { $0.name == name }) { properties.append(Property(name: name, value: usualKind(name) == .list ? .list([]) : .empty)) }
        }
        let beside = host?.finder?.relativePath(url).map(FolderMap.folder) ?? ""
        host?.addNote(in: folder ?? beside, "New note in “\(url.deletingPathExtension().lastPathComponent)”", with: properties) { [weak self] path in
            guard let self else { return }
            self.newest = path
            self.refresh(evenIfSame: true)
            guard self.newest != nil else { return }
            self.newest = nil
            self.say("“\((FolderMap.name(path) as NSString).deletingPathExtension)” was made, but is not one of the notes shown here")
        }
    }

    /// Goes to the first value a new note still needs.
    func startFilling(_ line: Int) {
        guard let grid = grid.grid, let row = grid.row(line) else { return }
        let empty = grid.columns.indices.first { Database.own(grid.columns[$0]) != nil && grid.value(row, grid.columns[$0]).isEmpty && kind(grid.columns[$0], row) != .checkbox }
        view.window?.makeFirstResponder(self.grid)
        self.grid.go(to: .init(line: line, column: empty ?? 0))
        if empty != nil { self.grid.edit(self.grid.place) }
    }
}
