import Foundation

/// What the Drawbridge shows when nothing is typed. Each has a tab.
enum Slab: String, CaseIterable {
    case coffer, outline, tasks, daily, properties

    var title: String {
        switch self {
        case .coffer: "Coffer"
        case .outline: "Outline"
        case .tasks: "Tasks"
        case .daily: "Daily"
        case .properties: "Properties"
        }
    }

    var icon: String {
        switch self {
        case .coffer: "house"
        case .outline: "list.bullet.indent"
        case .tasks: "checklist"
        case .daily: "calendar"
        case .properties: "list.bullet.rectangle"
        }
    }

    /// The keys that do something here.
    var hints: String {
        switch self {
        case .coffer: "← → other slabs    ↓ into the list    ← → close and open folders    ⇥ rename, move and more"
        case .outline: "↩ go to a heading    ⌥↑ ⌥↓ move its section    ⌥← ⌥→ change its level"
        case .tasks: "Space checks a task off    ↩ goes to it in its note    → more to do with it"
        case .daily: "↓ then ← → choose a day    ⌥← ⌥→ other weeks    Space checks off    ! adds"
        case .properties: "← → close and open properties and values    ⇥ makes a database of one"
        }
    }

    /// What it says when there is nothing on it.
    var empty: String { self == .properties ? "No note has properties yet. Type /property in a note to add one." : "Open a note to see its outline." }
}

/// What is on each slab.
extension DrawbridgeSearch {
    /// Stands for the list of recent notes among the folders that are open. No path has a colon.
    static let recentFold = ":recent"

    /// `open` holds the paths of the folders that are open, or the task groups shown whole.
    func groups(on slab: Slab, open: Set<String>) -> [DrawbridgeGroup] {
        switch slab {
        case .coffer: coffer(open)
        case .outline: outline()
        case .tasks: tasks(whole: open)
        case .daily: daily()
        case .properties: properties(open)
        }
    }

    // MARK: Coffer

    private func coffer(_ open: Set<String>) -> [DrawbridgeGroup] {
        let known = Set(index.paths), counts = folderCounts()
        var head = DrawbridgeResult(title: root.lastPathComponent, icon: "house", action: .show(.coffers))
        head.detail = [Self.count(index.notes.count), Self.count(counts.count, "folder"), hint("↩ switches Coffer", phone: "tap to switch Coffer")].joined(separator: " · ")
        head.path = ""
        var groups = [DrawbridgeGroup(title: "", results: [head])]

        let pinned = pins.paths.filter(known.contains)
        if !pinned.isEmpty { groups.append(DrawbridgeGroup(title: "Pinned", results: pinned.map { path in var row = note(path); row.path = path; return row })) }

        let recent = recent().filter { if case .open(let path, _) = $0.action { !pinned.contains(path) } else { true } }.prefix(5)
        if !recent.isEmpty {
            let isOpen = open.contains(Self.recentFold)
            let fold = DrawbridgeResult(title: "Recent", detail: "\(recent.count)", icon: isOpen ? "chevron.down" : "chevron.right", action: .fold(Self.recentFold), isOpen: isOpen)
            groups.append(DrawbridgeGroup(title: "", results: [fold] + (isOpen ? recent.map { var r = $0; r.indent = 1; return r } : [])))
        }
        // Read from disk, so that empty folders show too.
        var files: [DrawbridgeResult] = []
        add(FileNode(url: root, isFolder: true), 0, open, counts, to: &files)
        groups.append(DrawbridgeGroup(title: "Files", results: files))
        return groups
    }

    private func add(_ folder: FileNode, _ level: Int, _ open: Set<String>, _ counts: [String: Int], to rows: inout [DrawbridgeResult]) {
        for node in folder.children {
            let path = String(node.url.path.dropFirst(root.path.count + 1))
            guard node.isFolder else {
                var row = note(path)
                row.title = node.title
                (row.detail, row.indent, row.iconColor) = ("", level, path == current ? .accent : .secondary)
                row.path = path
                rows.append(row)
                continue
            }
            let isOpen = open.contains(path)
            rows.append(DrawbridgeResult(title: node.name, detail: "\(counts[path] ?? 0)", icon: isOpen ? "chevron.down" : "chevron.right",
                                         action: .fold(path), indent: level, isOpen: isOpen, path: path))
            if isOpen { add(node, level + 1, open, counts, to: &rows) }
        }
    }

    // MARK: Outline

    private func outline() -> [DrawbridgeGroup] {
        guard let current, let shown = index.notes[current] else { return [] }
        let all = headings(), top = all.map(\.level).min() ?? 1
        var groups = [DrawbridgeGroup(title: "Headings in \(shown.title)", results: all.map { h in
            DrawbridgeResult(title: h.text.isEmpty ? "Untitled" : h.text, icon: "number", action: .open(current, line: h.line), insert: headingLink(current, h.text), indent: h.level - top)
        })]
        if all.isEmpty { groups[0].results = [DrawbridgeResult(title: "This note has no headings.", icon: "info.circle", action: .none)] }
        let from = index.links(from: current).count, to = index.backlinks(to: current).count
        let links = [("Links from this note", from, "arrow.up.right", DrawbridgeList.linksFrom(current)), ("Links to this note", to, "arrow.down.left", .linksTo(current))]
            .filter { $0.1 > 0 }.map { DrawbridgeResult(title: $0.0, detail: "\($0.1)", icon: $0.2, action: .show($0.3)) }
        return groups + (links.isEmpty ? [] : [DrawbridgeGroup(title: "Links", results: links)])
    }

    // MARK: Lists opened from a row

    func groups(_ list: DrawbridgeList) -> [DrawbridgeGroup] {
        switch list {
        case .tag(let tag): [notes(tagged: tag)]
        case .linksTo(let path): [links(to: path)]
        case .linksFrom(let path): [links(from: path)]
        case .task(let item): [actions(for: item)]
        case .dueDates(let item): [dueDates(for: item)]
        case .taskView: taskOptions()
        case .file(let path): [actions(forFile: path)]
        case .moveFile(let path): [destinations(for: path)]
        case .property(let name): [actions(forProperty: name)]
        case .coffers: coffers()
        case .coffer(let place): [actions(forCoffer: place)]
        }
    }

    private func notes(tagged tag: String) -> DrawbridgeGroup {
        let results = index.notes(tagged: tag).map { note($0) }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        return DrawbridgeGroup(title: "Notes tagged #\(tag)", results: results)
    }

    private func links(to path: String) -> DrawbridgeGroup {
        DrawbridgeGroup(title: "Links to \(title(path))", results: index.backlinks(to: path).prefix(Self.mostInGroup).map { link in
            var row = note(link.note, line: link.line)
            row.excerpt = excerpts.excerpt(link.note, link.line, "")
            return row
        })
    }

    private func links(from path: String) -> DrawbridgeGroup {
        DrawbridgeGroup(title: "Links from \(title(path))", results: index.links(from: path).prefix(Self.mostInGroup).map { link, target in
            if let target {
                var row = note(target)
                if let heading = link.heading { row.detail = "# " + heading }
                return row
            }
            // Embedded files that are missing can't be made.
            let isNote = !link.isEmbed && FileKind(ext: (link.name as NSString).pathExtension) == nil && !link.name.contains("/")
            return DrawbridgeResult(title: link.name, detail: isNote ? hint("not made yet · ↩ makes it", phone: "not made yet · tap to make it") : "missing", icon: "questionmark.circle", action: isNote ? .create(link.name) : .none)
        })
    }

    private func title(_ path: String) -> String { index.notes[path]?.title ?? FolderMap.name(path) }
}
