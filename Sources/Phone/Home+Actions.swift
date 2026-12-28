import UIKit

/// Doing what is chosen in the Drawbridge, and following links.
extension Home {
    /// For what closes the Drawbridge. It does the rest itself.
    func perform(_ action: DrawbridgeResult.Action) {
        switch action {
        case .open(let path, let line):
            guard let file = finder?.file(at: path) else { return gone(path) }
            show(file)
            if let line { notePage?.show(line: line) }
        case .openTask(let item):
            guard let file = finder?.file(at: item.note) else { return gone(item.note) }
            show(file)
            notePage?.show(line: item.task.line, caretAtEnd: true)
        case .openDay(let day): open(day)
        case .file(let action, let path): perform(action, path)
        case .moveFile(let path, let folder): move(path, into: folder)
        case .create(let name): attempt { try create(name, beside: shown) }
        case .run(let command):
            usage.record(.command, command.id)
            command.run(self)
        case .useTheme(let name): ThemeStore.shared.choose(name)
        case .openCoffer(let place): openCoffer(at: place)
        case .newCoffer: newCoffer()
        case .show, .showAll, .showFolder, .fold, .type, .change, .addTask, .useTaskView, .chooseDay, .addToDay, .carryOver, .moveTask, .openPlanner, .groupBy, .forgetCoffer, .none: break
        }
    }

    private func gone(_ path: String) { tell("“\(FolderMap.name(path))” is no longer there") }

    private func create(_ name: String, beside note: URL?) throws {
        guard let finder else { return }
        let file = try finder.makeNote(name, beside: note ?? finder.root.appendingPathComponent("-"))
        show(file)
        notePage?.whenLoaded { [weak self] in self?.notePage?.text.becomeFirstResponder() }
        indexer?.refresh()
    }

    // MARK: Links

    func follow(_ link: NoteLink, from note: URL) {
        guard let finder else { return }
        if link.name.isEmpty {
            if let heading = link.heading { notePage?.show(heading: heading) }
            return
        }
        if let file = finder.resolveLink(link.name, from: note) {
            show(file)
            if let heading = link.heading { notePage?.show(heading: heading) }
            return
        }
        let kind = FileKind(ext: (link.name as NSString).pathExtension)
        guard kind == nil || kind == .note else { return gone(link.name) }
        confirm("Make a note called “\(link.name)”?", "This link does not lead to a note yet.", "Make Note") { [weak self] in
            self?.attempt { try self?.create(link.name, beside: note) }
        }
    }

    func open(_ embed: Embed, from note: URL) {
        guard let file = finder?.resolve(embed.target, from: note) else { return gone(embed.target) }
        show(file)
        if let number = embed.page { (page as? DocumentPage)?.go(to: number) }
    }

    // MARK: Changing notes

    /// Changes a note on its page, where it can be undone, or on disk if it is not open.
    func edit(_ path: String, _ make: @escaping ([UInt16]) -> TextEdit?, then done: @escaping () -> Void = {}) {
        guard let file = finder?.file(at: path) else { return gone(path) }
        if let note = pages[file] as? NotePage {
            return note.whenLoaded { [weak self] in
                if let change = make(Array(note.text.text.utf16)) {
                    note.text.replace(change.range, with: change.text)
                    note.save()
                    done()
                }
                self?.indexer?.refresh()
            }
        }
        NoteFile.edit(file, make) { [weak self] result in
            switch result {
            case .success(let isChanged): if isChanged { done() }
            case .failure(let error): self?.tell("“\(FolderMap.name(path))” could not be changed", error.localizedDescription)
            }
            self?.indexer?.refresh()
        }
    }

    func change(_ item: TaskItem, _ change: TaskChange) { edit(item.note, { TaskEditor.edit($0, item.task, change) }) }

    func addTask(_ text: String, due: Day?) {
        guard let finder else { return }
        attempt {
            let inbox = DrawbridgeSearch.inbox
            if finder.file(at: inbox) == nil { try Data().write(to: finder.root.appendingPathComponent(inbox), options: .withoutOverwriting) }
            edit(inbox, { TaskEditor.add(text, due: due, to: $0) })
        }
    }

    // MARK: Days

    private func make(_ day: Day) throws -> String { try finder?.makeNote(for: day, text: text) ?? DailyNote.path(day) }

    func open(_ day: Day) {
        attempt {
            let path = try make(day)
            if let file = finder?.file(at: path) { show(file) }
            indexer?.refresh()
        }
    }

    func add(_ typed: String, to day: Day) {
        let (line, section) = DailyNote.line(for: typed)
        attempt { edit(try make(day), { DailyNote.add([line], to: section, in: $0) }) }
    }

    func carryOver(to day: Day) {
        let tasks = search()?.tasksToCarry(to: day) ?? []
        guard !tasks.isEmpty else { return }
        attempt { edit(try make(day), { DailyNote.add(tasks.map { "- [ ] " + $0.task.text }, to: .tasks, in: $0) }) }
    }

    /// Written to its new day before it is taken out of the old one, so that it can't be lost.
    func move(_ task: TaskItem, to day: Day) {
        guard let from = DailyNote.day(of: task.note), let text = text(of: task.note) else { return }
        let item = PlanItem(task, from)
        guard let (_, lines) = DailyNote.take(item, for: .same, from: Array(text.utf16)) else { return }
        attempt {
            edit(try make(day), { DailyNote.put(lines, nil, in: $0) }) { [weak self] in
                self?.edit(task.note, { DailyNote.take(item, for: .same, from: $0)?.edit })
            }
        }
    }
}
