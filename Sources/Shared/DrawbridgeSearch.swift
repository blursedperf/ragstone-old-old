import Foundation

/// Works out what the Drawbridge shows for what has been typed.
struct DrawbridgeSearch {
    private static let perGroup = 6
    static let mostInGroup = 200

    let root: URL
    /// Where the notes folder is, in words.
    let place: String
    let index: NoteIndex
    let usage: Usage
    let pins: Pins
    let shortcuts: ShortcutStore
    /// The commands that would do something now.
    let commands: () -> [Command]
    /// The open note's path, and its headings as they are in the editor.
    let current: String?
    let headings: () -> [NoteFacts.Heading]
    let excerpts: ExcerptReader
    /// A note's text as it is now.
    let text: (String) -> String?
    /// The notes and their properties.
    let rows: () -> [DataRow]
    var taskView = TaskView()
    /// The day the Daily slab is on, and whether that is the slab showing.
    var day = Day.today()
    var isDaily = false

    /// `only` shows the whole of one group.
    func groups(for typed: String, only: String? = nil) -> [DrawbridgeGroup] {
        let (mode, text) = DrawbridgeMode.parse(typed)
        let found: [(String, [DrawbridgeResult])] = switch mode {
        case .all: text.isEmpty ? [] : everything(text)
        case .commands: commandGroups(text)
        case .newNote: [("New note", newNote(text))]
        case .newTask: [("New task", newTask(text))]
        case .tags: [("Tags", tags(text)), ("Folders", folders(text))]
        case .headings: [("Headings", headingsHere(text))]
        case .shortcuts: shortcutGroups(text)
        }
        // Lists that are there to be browsed are shown whole.
        let limit = mode == .all && only == nil ? Self.perGroup : Self.mostInGroup
        return found.filter { !$0.1.isEmpty && (only == nil || $0.0 == only) }.map { title, results in
            // The file is only read for the rows that show.
            var shown = Array(results.prefix(limit))
            for i in shown.indices { if case .open(let path, let line?) = shown[i].action, shown[i].icon == "text.magnifyingglass" {
                shown[i].excerpt = excerpts.excerpt(path, line, text)
            } }
            return DrawbridgeGroup(title: title, results: shown, total: results.count)
        }
    }

    // MARK: Notes and files

    func note(_ path: String, line: Int? = nil) -> DrawbridgeResult {
        let isNote = index.notes[path] != nil
        let kind = FileKind(ext: (path as NSString).pathExtension)
        let title = isNote ? index.notes[path]!.title : kind == .database ? (FolderMap.name(path) as NSString).deletingPathExtension : FolderMap.name(path)
        return DrawbridgeResult(title: title, detail: FolderMap.folder(path), icon: kind.symbol, action: .open(path, line: line),
                           insert: index.linkName(to: path, from: current ?? "").map { "[[\($0)]]" })
    }

    func recent() -> [DrawbridgeResult] {
        let known = Set(index.paths)
        return usage.recent(.note).filter { known.contains($0) && $0 != current }.map { note($0) }
    }

    private func everything(_ text: String) -> [(String, [DrawbridgeResult])] {
        let hasOperators = text.contains("\"") || text.split(separator: " ").contains { $0.hasPrefix("-") }
        var seen: Set<String> = []
        var notes: [(Double, DrawbridgeResult)] = index.search(text, limit: .max).map { hit in
            seen.insert(hit.note)
            var result = note(hit.note)
            switch hit.kind {
            case .title: break
            case .heading(let heading):
                result = note(hit.note, line: hit.line)
                result.detail = "# " + heading
                result.icon = "number"
                result.insert = headingLink(hit.note, heading)
            case .text:
                result = note(hit.note, line: hit.line)
                result.icon = "text.magnifyingglass"
            }
            return (Double(hit.score) + usage.score(.note, hit.note), result)
        }
        var files: [(Double, DrawbridgeResult)] = [], databases = files
        if !hasOperators {
            // Names that fit loosely: "gp" for "Garden plan".
            for path in index.paths where !seen.contains(path) {
                let result = note(path)
                guard let score = WordMatch.score(text, result.title) else { continue }
                if FileKind(ext: (path as NSString).pathExtension) == .database { databases.append((score + usage.score(.note, path), result)) } else if index.notes[path] == nil { files.append((score + usage.score(.note, path), result)) } else {
                    notes.append((min(score, 60) + usage.score(.note, path), result))
                }
            }
        }
        let names = Set(index.notes.values.lazy.map { $0.title.lowercased() })
        let create = hasOperators || names.contains(text.lowercased()) ? [] : newNote(text).filter { if case .create = $0.action { true } else { false } }
        return [("Notes", Self.best(notes)), ("Databases", Self.best(databases)), ("Files", Self.best(files)), ("Commands", matching(text)), ("New note", create)]
    }

    private static func best(_ scored: [(Double, DrawbridgeResult)]) -> [DrawbridgeResult] {
        scored.enumerated().sorted { ($0.element.0, -$0.offset) > ($1.element.0, -$1.offset) }.map(\.element.1)
    }

    private func newNote(_ name: String) -> [DrawbridgeResult] {
        guard !name.isEmpty else { return [DrawbridgeResult(title: "Type a name for the new note", icon: "square.and.pencil", action: .none)] }
        let same = index.paths.filter { index.notes[$0]?.title.caseInsensitiveCompare(name) == .orderedSame }.map { path in
            var result = note(path)
            result.detail = "already exists" + (result.detail.isEmpty ? "" : " in \(result.detail)")
            return result
        }
        guard (try? NoteIO.validName(name)) != nil else { return same + [DrawbridgeResult(title: NoteError.badName.localizedDescription, icon: "exclamationmark.triangle", action: .none)] }
        let folder = current.map(FolderMap.folder) ?? ""
        return same + [DrawbridgeResult(title: "Create note “\(name)”", detail: folder.isEmpty ? "in the top folder" : "in \(folder)", icon: "square.and.pencil", action: .create(name))]
    }

    // MARK: Headings, tags and folders

    func headingLink(_ path: String, _ heading: String) -> String? {
        guard !heading.contains(where: { "[]|#^".contains($0) }) else { return nil }
        if path == current { return "[[#\(heading)]]" }
        return index.linkName(to: path, from: current ?? "").map { "[[\($0)#\(heading)]]" }
    }

    private func headingsHere(_ text: String) -> [DrawbridgeResult] {
        guard let current else { return [] }
        let all = headings().map { h in
            (h, DrawbridgeResult(title: h.text, detail: String(repeating: "#", count: h.level), icon: "number", action: .open(current, line: h.line), insert: headingLink(current, h.text)))
        }
        if text.isEmpty { return all.map(\.1) }
        return Self.best(all.compactMap { h, result in WordMatch.score(text, h.text).map { ($0, result) } })
    }

    private func tags(_ text: String) -> [DrawbridgeResult] {
        let all = index.tags().map { tag in
            (tag.name, DrawbridgeResult(title: "#" + tag.name, detail: Self.count(tag.count), icon: "tag", action: .show(.tag(tag.name)), insert: "#" + tag.name))
        }
        if text.isEmpty { return all.map(\.1) }
        return Self.best(all.compactMap { name, result in WordMatch.score(text, name).map { ($0, result) } })
    }

    /// How many files are in each folder and those inside it.
    func folderCounts() -> [String: Int] {
        var counts: [String: Int] = [:]
        for path in index.paths {
            var folder = FolderMap.folder(path)
            while !folder.isEmpty { counts[folder, default: 0] += 1; folder = FolderMap.folder(folder) }
        }
        return counts
    }

    private func folders(_ text: String) -> [DrawbridgeResult] {
        let counts = folderCounts()
        let all = counts.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { path in
            (path, DrawbridgeResult(title: FolderMap.name(path), detail: [FolderMap.folder(path), Self.count(counts[path]!, "file")].filter { !$0.isEmpty }.joined(separator: " · "),
                               icon: "folder", action: .showFolder(path)))
        }
        if text.isEmpty { return all.map(\.1) }
        return Self.best(all.compactMap { path, result in WordMatch.score(text, anyOf: [FolderMap.name(path), path]).map { ($0, result) } })
    }

    static func count(_ n: Int, _ what: String = "note") -> String { "\(n) \(what)\(n == 1 ? "" : "s")" }

    // MARK: Commands

    private func row(_ command: Command) -> DrawbridgeResult {
        DrawbridgeResult(title: command.title, icon: "command", keys: shortcuts.shortcut(for: command)?.symbols ?? "", action: .run(command))
    }

    private func matching(_ text: String) -> [DrawbridgeResult] {
        var found: [(Double, DrawbridgeResult)] = commands().compactMap { command in
            WordMatch.score(text, anyOf: [command.title] + command.aliases).map { ($0 + usage.score(.command, command.id), row(command)) }
        }
        for theme in ThemeStore.shared.builtIn + ThemeStore.shared.added {
            let title = "Theme: \(theme.name)", modes = [false, true].filter(theme.has)
            if let score = WordMatch.score(text, title) { found.append((score - 1, DrawbridgeResult(title: title, detail: modes.count == 2 ? "" : modes[0] ? "in dark mode" : "in light mode", icon: "paintpalette", action: .useTheme(theme.name)))) }
        }
        return Self.best(found)
    }

    /// With nothing typed, all of them: the ones used lately, then by menu.
    private func commandGroups(_ text: String) -> [(String, [DrawbridgeResult])] {
        guard text.isEmpty else { return [("Commands", matching(text))] }
        let now = commands()
        let recent = usage.recent(.command).prefix(5).compactMap { id in now.first { $0.id == id } }
        let rest = Set(now.map(\.id)).subtracting(recent.map(\.id))
        return [("Used lately", recent.map(row))] + CommandList.menus.map { menu in
            (menu.title, menu.groups.flatMap { $0 }.filter { rest.contains($0.id) }.map(row))
        }
    }

    private func shortcutGroups(_ text: String) -> [(String, [DrawbridgeResult])] {
        let keys = [("↑ ↓", "Move through the results"), ("↩", "Open, or do it"), ("⇧↩", "Insert as a link in your note"), ("← →", "Other slabs, or close and open a folder"), ("⌘1 to ⌘5", "Go to a slab"), ("⌥← ⌥→", "On Daily, the week before or after"), ("Space", "Check off a task"), ("⎋", "Go back a step, or close")]
            .map { DrawbridgeResult(title: $0.1, icon: "keyboard", keys: $0.0, action: .none) }
        let prefixes = DrawbridgeMode.allCases.filter { $0 != .all && $0 != .shortcuts }.map { DrawbridgeResult(title: $0.title, icon: "keyboard", keys: $0.rawValue, action: .type($0.rawValue)) }
        let menus = CommandList.menus.map { menu in
            (menu.title, menu.groups.flatMap { $0 }.filter { !$0.isHidden && shortcuts.shortcut(for: $0) != nil }.map(row))
        }
        let all = [("In the Drawbridge", keys), ("Type first", prefixes)] + menus
        if text.isEmpty { return all }
        return all.map { title, results in (title, results.filter { WordMatch.score(text, $0.title) != nil || $0.keys.localizedCaseInsensitiveContains(text) }) }
    }
}

/// Reads the lines that a search found. Each note is read once while the Drawbridge is open.
final class ExcerptReader {
    var root: URL?
    private var notes: [String: String] = [:]

    func excerpt(_ path: String, _ line: Int, _ typed: String) -> Excerpt? {
        guard let root else { return nil }
        if notes[path] == nil { notes[path] = (try? NoteIO.read(root.appendingPathComponent(path, isDirectory: false)))?.text ?? "" }
        return Excerpt(line: line, of: notes[path]!, for: SearchQuery(typed))
    }

    func forget() { notes = [:] }
}
