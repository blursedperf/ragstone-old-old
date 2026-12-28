import AppKit

/// Notes for days: opening and making them, and changing what they plan.
extension MainWindowController {
    // MARK: Commands

    @objc func showDaily(_ sender: Any?) {
        guard let window, tabs.finder != nil else { return }
        drawbridge.open(over: window)
        drawbridge.show(.daily)
    }

    /// The menu item's tag is how many days from today.
    @objc func openDay(_ sender: NSMenuItem) { open(.today() + sender.tag) }

    /// Goes to the day's note before or after the open one, or today if another note is open.
    @objc func openNextDay(_ sender: NSMenuItem) {
        guard let finder = tabs.finder else { return }
        let from = content.file.flatMap { DailyNote.day(of: $0.path(in: finder.root)) } ?? .today()
        let days = (indexer?.index.paths ?? []).compactMap(DailyNote.day)
        let next = sender.tag > 0 ? days.filter { $0 > from }.min() : days.filter { $0 < from }.max()
        if let next { open(next) } else { NSSound.beep() }
    }

    @objc func carryOverToToday(_ sender: Any?) { carryOver(to: .today()) }

    // MARK: Actions

    func open(_ day: Day) {
        guard let finder = tabs.finder else { return }
        attempt(day) {
            let path = try make(day)
            if let file = finder.file(at: path) { show(file) }
        }
    }

    func add(_ typed: String, to day: Day) {
        let (line, section) = DailyNote.line(for: typed)
        attempt(day) { _ = try edit(make(day)) { DailyNote.add([line], to: section, in: $0) } }
    }

    func carryOver(to day: Day) {
        let tasks = drawbridge.search()?.tasksToCarry(to: day) ?? []
        guard !tasks.isEmpty else { return NSSound.beep() }
        attempt(day) { _ = try edit(make(day)) { DailyNote.add(tasks.map { "- [ ] " + $0.task.text }, to: .tasks, in: $0) } }
    }

    /// Writes the task to its new day before taking it out of the old one, so that it can't be lost.
    func move(_ item: TaskItem, to day: Day) {
        attempt(day) {
            guard let text = text(of: item.note), let (_, lines) = DailyNote.take(item.task, from: Array(text.utf16)) else { return NSSound.beep() }
            let section: DailyNote.Section = DailyNote.timed(item.task.text) == nil ? .tasks : .schedule
            guard try edit(make(day), { DailyNote.add(lines, to: section, in: $0) }) else { return NSSound.beep() }
            if try !edit(item.note, { DailyNote.take(item.task, from: $0)?.edit }) { NSSound.beep() }
        }
    }

    // MARK: Parts

    /// The path of a day's note, which is made if it is not there.
    private func make(_ day: Day) throws -> String {
        let path = DailyNote.path(day)
        guard let finder = tabs.finder, finder.file(at: path) == nil else { return path }
        let folder = try finder.makeFolder([DailyNote.folder])
        try Data(DailyNote.new(day).utf8).write(to: folder.appendingPathComponent(day.text + ".md"), options: .withoutOverwriting)
        sidebar.refresh()
        return path
    }

    private func attempt(_ day: Day, _ work: () throws -> Void) {
        do { try work() } catch { report(error, DailyNote.path(day)) }
        indexer?.refresh()
    }

    /// A note's text as it is in its tab, or else on disk. Nil if it can't be read, or if iCloud
    /// has moved it off this Mac.
    func text(of path: String) -> String? {
        guard let file = tabs.finder?.file(at: path) else { return nil }
        if let editor = tabs.tabs.first(where: { $0.editor.note == file })?.editor { return editor.textView.string }
        if Fingerprint(file)?.isOffloaded == true { return nil }
        return try? NoteIO.read(file).text
    }
}

private extension URL {
    func path(in root: URL) -> String { String(path.dropFirst(root.path.count + 1)) }
}
