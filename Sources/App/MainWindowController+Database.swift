import AppKit

/// What a database needs from the window: the notes, and ways to open, change and make them.
protocol DatabaseHost: AnyObject {
    var dataRows: [DataRow] { get }
    var finder: FileFinder? { get }
    func openNote(_ path: String, inSameTab: Bool)
    func openLink(_ name: String, from path: String)
    func rename(note path: String)
    /// Returns what the property was, or nil if the note did not have it. A nil value takes it out.
    func setProperty(_ name: String, of path: String, to value: Property.Value?) throws -> Property.Value?
    func addNote(in folder: String, _ title: String, with properties: [Property], _ made: @escaping (String) -> Void)
    /// Its file was written, and may be open elsewhere too.
    func databaseChanged(_ url: URL)
    func report(_ error: Error, _ path: String)
}

/// The notes as databases see them. What was just written is known at once, before the index has caught up.
struct DatabaseRows {
    private var known: [DataRow]?
    private var fresh: [String: (row: DataRow, file: Fingerprint?)] = [:]

    mutating func all(_ index: NoteIndex) -> [DataRow] {
        if let known { return known }
        for (path, new) in fresh {
            // The index has read it since, or it was changed again after that.
            if let print = index.notes[path]?.fingerprint, let own = new.file, print == own || print.modified > own.modified { fresh[path] = nil }
        }
        var rows = index.notes.values.filter { fresh[$0.path] == nil }.map { DataRow($0.path, $0.facts, $0.fingerprint) }
        rows += fresh.values.map(\.row)
        known = rows
        return rows
    }

    mutating func forget() { known = nil }
    mutating func forget(where isGone: (String) -> Bool) { fresh = fresh.filter { !isGone($0.key) }; known = nil }

    mutating func set(_ path: String, _ text: String, _ file: Fingerprint?) {
        fresh[path] = (DataRow(path, NoteFacts(Array(text.utf16)), file), file)
        known = nil
    }
}

extension MainWindowController: DatabaseHost {
    var finder: FileFinder? { tabs.finder }
    var dataRows: [DataRow] { indexer.map { rows.all($0.index) } ?? [] }

    /// After the index has changed.
    func refreshDatabases() {
        rows.forget { finder?.file(at: $0) == nil }
        for tab in panes.allTabs { for database in tab.databases { database.refresh() } }
    }

    func databaseChanged(_ url: URL) {
        for database in panes.allTabs.flatMap(\.databases) where !database.isBlock && database.url == url { _ = database.diskChanged() }
    }

    // MARK: Making one

    @objc func newDatabase(_ sender: Any?) {
        guard currentFolder != nil else { return }
        ask("New database", "Make", "") { [weak self] in self?.makeDatabase($0) }
    }

    /// Shows every note, until it is given filters.
    func makeDatabase(_ name: String) {
        attempt {
            if let file = try makeFile(name, Database()) { show(file) }
        }
        filesChanged()
    }

    /// The notes that have a property, grouped by its values.
    func makeDatabase(groupedBy property: String) {
        // A property can be called what a file can't.
        let words = property.split { "/:\\*?\"<>|#^[]".contains($0) || $0.isWhitespace }.joined(separator: " ")
        let name = String(words.drop { $0 == "." || $0 == " " }.prefix(60))
        attempt {
            if let file = try makeFile(name, Database(groupedBy: property)) { show(file) }
        }
        filesChanged()
    }

    private func makeFile(_ name: String, _ database: Database) throws -> URL? {
        guard let folder = currentFolder else { return nil }
        var base = try name.allSatisfy(\.isWhitespace) ? "Database" : NoteIO.validName(name)
        if base.lowercased().hasSuffix(".base") { base = String(base.dropLast(5)) }
        let file = NoteIO.freeURL(in: folder, base: base, ext: "base")
        try Data(database.text.utf8).write(to: file, options: .withoutOverwriting)
        return file
    }

    /// Asks for a name, and puts a new database of the notes in this folder in the note.
    @objc func embedNewDatabase(_ sender: Any?) {
        guard editor.note != nil else { return }
        ask("New database in this note", "Make", "") { [weak self] in self?.embedDatabase(named: $0) }
    }

    func embedDatabase(named name: String) {
        attempt {
            guard let file = try makeFile(name, editor.newDatabase) else { return }
            editor.insertDatabase(file)
        }
        filesChanged()
    }

    // MARK: Notes

    func openNote(_ path: String, inSameTab: Bool) {
        guard let file = finder?.file(at: path) else { return NSSound.beep() }
        let pane = tabs, old = content
        show(file)
        // In the same tab, it takes the database's place.
        if inSameTab, content !== old, let index = pane.tabs.firstIndex(where: { $0 === old }) { pane.close(index) }
    }

    func openLink(_ name: String, from path: String) {
        guard let finder, let note = finder.file(at: path), let file = finder.resolveLink(name, from: note) else { return NSSound.beep() }
        show(file)
    }

    func rename(note path: String) { perform(.rename, path) }

    func setProperty(_ name: String, of path: String, to value: Property.Value?) throws -> Property.Value? {
        var was: Property.Value?
        _ = try edit(path) { units in
            was = PropertyChange.block(units)?.block.entry(name)?.property.value
            return try PropertyChange.edit(units, name, to: value)
        }
        read(path)
        indexer?.refresh()
        refreshDatabases()
        return was
    }

    private func read(_ path: String) {
        if let file = finder?.file(at: path), let text = text(of: path) { rows.set(path, text, Fingerprint(file)) }
    }

    func addNote(in folder: String, _ title: String, with properties: [Property], _ made: @escaping (String) -> Void) {
        askForNote(in: folder, title: title) { [weak self] choice in
            self?.makeNote(choice, with: properties) { path in
                self?.read(path)
                made(path)
                self?.filesChanged()
            }
        }
    }
}
