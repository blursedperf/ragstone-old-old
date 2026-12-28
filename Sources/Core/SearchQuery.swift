import Foundation

/// What someone typed to search for: words, "exact phrases" and -words to leave out.
/// Every word and phrase must be in a note. Words match from their start, so "gard" finds "garden".
struct SearchQuery {
    fileprivate(set) var words: [[UInt8]] = []
    fileprivate(set) var phrases: [[UInt8]] = []
    fileprivate(set) var excluded: [[UInt8]] = []

    init(_ typed: String) {
        // A quote that is still open runs to the end.
        for match in typed.prefix(500).matches(of: #/(-?)"([^"]*)"?|(\S+)/#) {
            if let phrase = match.2 {
                let text = SearchText.fold(phrase.split(whereSeparator: \.isWhitespace).joined(separator: " "))
                if !text.isEmpty { if match.1 == "-" { excluded.append(text) } else { phrases.append(text) } }
            } else if let word = match.3 {
                if word.hasPrefix("-") { excluded += Self.words(word.dropFirst()) } else { words += Self.words(word) }
            }
        }
    }

    var isEmpty: Bool { words.isEmpty && phrases.isEmpty }

    /// "well-known" is two words.
    private static func words(_ s: Substring) -> [[UInt8]] {
        SearchText.fold(String(s)).split { !SearchText.isWord($0) }.map(Array.init)
    }
}

/// A note's text without capitals or accents, as bytes, which are quick to search.
struct SearchText {
    let bytes: [UInt8]

    init(_ text: String) { bytes = Self.fold(text) }

    static func fold(_ s: String) -> [UInt8] {
        if s.utf8.allSatisfy({ $0 < 128 }) { return s.utf8.map { (65...90).contains($0) ? $0 + 32 : $0 } }
        return Array(s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).utf8)
    }

    /// Letters and digits. Every byte of a character beyond ASCII counts as one.
    static func isWord(_ b: UInt8) -> Bool { b >= 128 || (97...122).contains(b) || (48...57).contains(b) }

    /// Where `needle` first appears. For a word, only where a word starts.
    func find(_ needle: [UInt8], isWord: Bool) -> Int? {
        guard !needle.isEmpty else { return nil }
        return bytes.withUnsafeBytes { all in
            var from = 0
            while let base = all.baseAddress, let hit = memmem(base + from, all.count - from, needle, needle.count) {
                let at = base.distance(to: UnsafeRawPointer(hit))
                if !isWord || at == 0 || !Self.isWord(all[at - 1]) { return at }
                from = at + 1
            }
            return nil
        }
    }

    /// The line that holds the byte at `offset`, counted from 0 as BlockParser counts them.
    func line(at offset: Int) -> Int {
        var n = 0
        for i in 0..<offset {
            if bytes[i] == 10 || (bytes[i] == 13 && !(i + 1 < bytes.count && bytes[i + 1] == 10)) { n += 1 }
            // The paragraph separator, U+2029.
            if bytes[i] == 0xA9, i >= 2, bytes[i - 1] == 0x80, bytes[i - 2] == 0xE2 { n += 1 }
        }
        return n
    }
}
