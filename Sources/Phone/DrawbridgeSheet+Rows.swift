import UIKit

/// Filling the list, and what a tap on a row does.
extension DrawbridgeSheet: UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate {
    func tableView(_ table: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    func tableView(_ table: UITableView, cellForRowAt place: IndexPath) -> UITableViewCell {
        switch rows[place.row] {
        case .header(let title):
            let cell = table.dequeueReusableCell(withIdentifier: "header", for: place) as! DrawbridgeHeader
            cell.show(title)
            return cell
        case .back(let title):
            let cell = table.dequeueReusableCell(withIdentifier: "result", for: place) as! DrawbridgeCell
            cell.show(DrawbridgeResult(title: title, icon: "chevron.backward", action: .none))
            return cell
        case .result(let result):
            if let strip = result.strip {
                let cell = table.dequeueReusableCell(withIdentifier: "week", for: place) as! WeekCell
                cell.show(strip) { [weak self] in self?.choose($0) }
                return cell
            }
            let cell = table.dequeueReusableCell(withIdentifier: "result", for: place) as! DrawbridgeCell
            cell.show(result)
            if let task = result.task { cell.onIcon = { [weak self] in self?.change(task, .toggle(stamp: .today())) } }
            // On a phone there is no other button and no Tab key, so what else can be done has its own button.
            if let list = result.task.map(DrawbridgeList.task) ?? result.more, trail.last?.list != list { cell.onMore = { [weak self] in self?.open(list) } }
            return cell
        }
    }

    func tableView(_ table: UITableView, shouldHighlightRowAt place: IndexPath) -> Bool {
        switch rows[place.row] {
        case .header: return false
        case .back: return true
        case .result(let result): if case .none = result.action { return false } else { return result.strip == nil }
        }
    }

    func tableView(_ table: UITableView, didSelectRowAt place: IndexPath) {
        table.deselectRow(at: place, animated: true)
        switch rows[place.row] {
        case .header: break
        case .back: back()
        case .result(let result): perform(result.action)
        }
    }

    /// Go does the first thing in the list.
    func textFieldShouldReturn(_ field: UITextField) -> Bool {
        for case .result(let result) in rows {
            if case .none = result.action { continue }
            perform(result.action)
            break
        }
        return true
    }

    // MARK: Doing things

    func perform(_ action: DrawbridgeResult.Action) {
        switch action {
        case .none: break
        case .type(let text):
            type(text)
            field.becomeFirstResponder()
        case .show(let list): open(list)
        case .showAll(let group): showAll(group)
        case .change(let task, let new): change(task, new)
        case .useTaskView(let new):
            (taskView, wholeGroups) = (new, [])
            back(toStart: true)
        case .addTask(let text, let due):
            home.addTask(text, due: due)
            field.resignFirstResponder()
            show(.tasks)
        case .chooseDay(let day): choose(day)
        case .addToDay(let text, let day):
            home.add(text, to: day)
            self.day = day
            field.resignFirstResponder()
            show(.daily)
        case .carryOver(let day): home.carryOver(to: day)
        case .moveTask(let task, let day):
            home.move(task, to: day)
            back(toStart: true)
        case .fold(let path):
            openFolders.formSymmetricDifference([path])
            if trail.isEmpty { refresh() } else { back() }
        case .showFolder(let path): reveal(path)
        case .file(.pin, let path):
            home.perform(.pin, path)
            back(toStart: true)
        // These ask something first, over the sheet, and the list is still wanted afterwards.
        case .file(let what, let path) where what != .newNote:
            home.perform(what, path)
            back(toStart: true)
        case .moveFile:
            home.perform(action)
            back(toStart: true)
        case .forgetCoffer(let place):
            home.forgetCoffer(at: place)
            back()
        default: dismiss(animated: UIView.areAnimationsEnabled) { [home] in home.perform(action) }
        }
    }

    private func change(_ task: TaskItem, _ new: TaskChange) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        home.change(task, new)
        back(toStart: true)
    }

    private func choose(_ day: Day) {
        self.day = day
        refresh()
    }

    /// Opens a folder on the Coffer slab, with those it is in.
    private func reveal(_ path: String) {
        var folder = path
        while !folder.isEmpty { openFolders.insert(folder); folder = FolderMap.folder(folder) }
        field.resignFirstResponder()
        show(.coffer)
        let row = rows.firstIndex { if case .result(let result) = $0 { result.path == path } else { false } }
        if let row { table.scrollToRow(at: IndexPath(row: row, section: 0), at: .top, animated: false) }
    }
}
