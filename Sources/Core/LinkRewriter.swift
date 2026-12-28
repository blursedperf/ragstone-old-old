import Foundation

/// Works out how the links in a note must change after a file or folder moves, so that each
/// still leads to the same file. Links that still do, or never led anywhere, are left alone.
struct LinkRewriter {
    struct Edit: Equatable {
        /// In UTF-16 units of the note's text.
        var range: NSRange
        var text: String
    }

    private let move: Move
    private let now: FolderMap
    private let before: FolderMap

    /// `paths` are the files as they are after the move.
    init(_ move: Move, paths: [String]) {
        self.move = move
        now = FolderMap(paths)
        before = FolderMap(paths.map(move.before))
    }

    /// `note` is the note's path after the move. Edits are in order. `failed` counts links that
    /// cannot be written, because the new name has a character that links use themselves.
    func edits(for units: [UInt16], note: String) -> (edits: [Edit], failed: Int) {
        var edits: [Edit] = []
        var failed = 0
        for line in BlockParser.parse(units) {
            switch line.shape.kind {
            case .code, .fence, .frontMatter, .blank, .rule: continue
            default: break
            }
            let start = line.start + line.shape.bodyStart
            let body = units[start..<(line.start + line.shape.contentLength)]
            guard body.contains(U.lbracket) else { continue }
            for link in InlineParser.parse(Array(body)).links {
                guard let name = newName(for: link, in: note) else { continue }
                guard let text = Self.write(name, for: link) else { failed += 1; continue }
                edits.append(Edit(range: NSRange(location: start + link.nameRange.lowerBound, length: link.nameRange.count), text: text))
            }
        }
        return (edits, failed)
    }

    static func apply(_ edits: [Edit], to units: [UInt16]) -> [UInt16] {
        var units = units
        for e in edits.reversed() { units.replaceSubrange(e.range.lowerBound..<e.range.upperBound, with: Array(e.text.utf16)) }
        return units
    }

    // MARK: Choosing a name

    private func find(_ map: FolderMap, _ name: String, _ link: InlineParser.Link, _ note: String, byPath: Bool = false) -> String? {
        link.isEmbed ? map.resolve(name, from: note, byPath: byPath) : map.resolveLink(name, from: note, byPath: byPath)
    }

    /// Nil if the link needs no change.
    private func newName(for link: InlineParser.Link, in note: String) -> String? {
        let old = link.name
        guard let was = find(before, old, link, move.before(note)) else { return nil }
        let wanted = move.after(was)
        // A path that has gone out of date may still be found by its last part. Bring it up to date anyway.
        let isStale = old.contains("/") && find(before, old, link, move.before(note), byPath: true) != nil
            && find(now, old, link, note, byPath: true) == nil
        guard isStale || find(now, old, link, note) != wanted else { return nil }

        // Keep to the way the link was written: with or without its extension, and as a bare
        // name if it was one. The full path always works, so it comes last.
        let hadExtension = link.isEmbed || FileKind(ext: (old as NSString).pathExtension) != nil
        let path = hadExtension ? wanted : (wanted as NSString).deletingPathExtension
        let folder = FolderMap.folder(note)
        var choices = [path]
        if !folder.isEmpty, path.hasPrefix(folder + "/") {
            // A link written from the top folder stays that way. Otherwise it was from the note's own.
            let wasFromTop = was.lowercased().hasPrefix(old.lowercased())
            choices.insert(String(path.dropFirst(folder.count + 1)), at: wasFromTop ? 1 : 0)
        }
        if !old.contains("/") { choices.insert(FolderMap.name(path), at: 0) }
        // With the extension too, in case notes of two kinds share a name.
        return (choices + [wanted]).first { find(now, $0, link, note) == wanted }
    }

    private static func write(_ name: String, for link: InlineParser.Link) -> String? {
        if link.isEncoded { return Embed.encoded(name) }
        return name.contains { "[]|#^".contains($0) || $0.isNewline } ? nil : name
    }
}
