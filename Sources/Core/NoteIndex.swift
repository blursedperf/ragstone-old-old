import Foundation

/// One note in the index.
final class IndexedNote {
    let path: String
    let facts: NoteFacts
    /// Nil if the note could not be read, or there was no room to keep it.
    let text: SearchText?
    let fingerprint: Fingerprint?

    init(path: String, facts: NoteFacts, text: SearchText?, fingerprint: Fingerprint?) {
        (self.path, self.facts, self.text, self.fingerprint) = (path, facts, text, fingerprint)
    }

    var title: String { (FolderMap.name(path) as NSString).deletingPathExtension }
}

/// Everything known about the notes folder at one moment. It never changes once made, so any
/// thread can read it. It is only ever in memory: nothing from a note is written anywhere else.
struct NoteIndex {
    struct Reference: Equatable { var note: String; var line: Int }
    struct Hit: Equatable { var note: String; var line: Int; var score: Int }

    let paths: [String]
    let notes: [String: IndexedNote]
    /// For each note, the file each of its links leads to.
    private let targets: [String: [String?]]
    private let references: [String: [Reference]]

    init() { (paths, notes, targets, references) = ([], [:], [:], [:]) }

    /// `old` saves working out again what has not changed.
    init(paths: [String], notes: [String: IndexedNote], old: NoteIndex) {
        self.paths = paths
        self.notes = notes
        let samePaths = paths == old.paths
        let map = FolderMap(paths)
        var targets: [String: [String?]] = [:]
        var references: [String: [Reference]] = [:]
        for path in paths {
            guard let note = notes[path] else { continue }
            let found: [String?] = if samePaths, old.notes[path] === note, let known = old.targets[path] { known } else {
                note.facts.links.map { link in
                    if link.name.isEmpty { return path }
                    return link.isEmbed ? map.resolve(link.name, from: path) : map.resolveLink(link.name, from: path)
                }
            }
            targets[path] = found
            for (link, target) in zip(note.facts.links, found) {
                if let target, target != path { references[target, default: []].append(Reference(note: path, line: link.line)) }
            }
        }
        self.targets = targets
        self.references = references
    }

    // MARK: Links

    /// The links and embeds in other notes that lead to a file.
    func backlinks(to path: String) -> [Reference] { references[path] ?? [] }

    /// The links in a note, with the file each leads to.
    func links(from path: String) -> [(link: NoteFacts.Link, target: String?)] {
        guard let note = notes[path], let targets = targets[path] else { return [] }
        return Array(zip(note.facts.links, targets))
    }

    // MARK: Tags, tasks and properties

    /// Every tag and how many notes have it, in order. #Law and #law are one tag.
    func tags() -> [(name: String, count: Int)] {
        var counts: [String: (name: String, count: Int)] = [:]
        for path in paths {
            for tag in notes[path]?.facts.tags ?? [] { counts[tag.lowercased(), default: (tag, 0)].count += 1 }
        }
        return counts.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The notes with a tag, or with one inside it: "law" also finds #law/contract.
    func notes(tagged tag: String) -> [String] {
        let tag = tag.lowercased()
        return paths.filter { path in
            notes[path]?.facts.tags.contains { $0.lowercased() == tag || $0.lowercased().hasPrefix(tag + "/") } == true
        }
    }

    func tasks() -> [(note: String, task: NoteFacts.Task)] {
        paths.flatMap { path in (notes[path]?.facts.tasks ?? []).map { (path, $0) } }
    }

    // MARK: Search

    /// The notes that match, best first: by title, then heading, then text.
    func search(_ typed: String, limit: Int = 50) -> [Hit] {
        let query = SearchQuery(typed)
        guard !query.isEmpty else { return [] }
        var hits: [Hit] = []
        for path in paths { if let note = notes[path], let hit = Self.match(note, query) { hits.append(hit) } }
        hits.sort { ($1.score, $0.note.utf8.count, $0.note) < ($0.score, $1.note.utf8.count, $1.note) }
        return Array(hits.prefix(limit))
    }

    private static func match(_ note: IndexedNote, _ query: SearchQuery) -> Hit? {
        let title = SearchText(note.title)
        let wanted = query.phrases.map { ($0, false) } + query.words.map { ($0, true) }
        if query.excluded.contains(where: { title.find($0, isWord: true) != nil || note.text?.find($0, isWord: true) != nil }) { return nil }
        var score = 0, first: Int?
        for (needle, isWord) in wanted {
            let inTitle = title.find(needle, isWord: isWord), inText = note.text?.find(needle, isWord: isWord)
            guard inTitle != nil || inText != nil else { return nil }
            if let inTitle { score += inTitle == 0 ? 120 : 100 }
            if let inText { first = min(first ?? inText, inText) }
        }
        // Only notes that match get this far, so folding their headings here is cheap.
        var line = first.flatMap { note.text?.line(at: $0) } ?? 0
        let headings = note.facts.headings.map { (SearchText($0.text), $0.line) }
        let best = headings.map { h in (wanted.filter { h.0.find($0.0, isWord: $0.1) != nil }.count, h.1) }.max { ($0.0, $1.1) < ($1.0, $0.1) }
        if let best, best.0 > 0 {
            score += best.0 * 30
            if best.0 == wanted.count { line = best.1 }
        }
        return Hit(note: note.path, line: line, score: score)
    }
}
