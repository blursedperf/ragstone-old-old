import Foundation

/// The part of a line that a search found, as it reads without Markdown marks.
struct Excerpt: Equatable {
    private static let length = 160
    var text: String
    /// Where the words searched for are.
    var hits: [NSRange]

    init(line n: Int, of note: String, for query: SearchQuery) {
        let units = Array(note.utf16), lines = BlockParser.parse(units)
        guard lines.indices.contains(n) else { (text, hits) = ("", []); return }
        let line = lines[n]
        let body = Array(units[(line.start + line.shape.bodyStart)..<(line.start + line.shape.contentLength)].prefix(InlineParser.maxLength))
        let styles = InlineParser.styles(for: body)
        var shown = String(decoding: body.indices.lazy.filter { !styles[$0].contains(.syntax) }.map { body[$0] }, as: UTF16.self) as NSString

        // Start near the first word found, if it is far along the line.
        if let first = Self.find(query, in: shown).map(\.location).min(), first > 60 {
            let space = shown.range(of: " ", options: [], range: NSRange(location: first - 40, length: 40))
            let from = space.location == NSNotFound ? first : NSMaxRange(space)
            shown = "…" + shown.substring(from: from) as NSString
        }
        if shown.length > Self.length {
            let end = shown.rangeOfComposedCharacterSequence(at: Self.length).location
            shown = shown.substring(to: end) + "…" as NSString
        }
        text = shown as String
        hits = Self.find(query, in: shown)
    }

    private static func find(_ query: SearchQuery, in text: NSString) -> [NSRange] {
        let wanted = query.words.map { ($0, true) } + query.phrases.map { ($0, false) }
        var found: [NSRange] = []
        for (needle, isWord) in wanted {
            let needle = String(decoding: needle, as: UTF8.self)
            var from = 0
            while from < text.length {
                let hit = text.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive], range: NSRange(location: from, length: text.length - from))
                guard hit.location != NSNotFound, hit.length > 0 else { break }
                if !isWord || hit.location == 0 || !U.isWord(text.character(at: hit.location - 1)) { found.append(hit) }
                from = NSMaxRange(hit)
            }
        }
        return found.sorted { $0.location < $1.location }
    }
}
