import Foundation

/// What is written between the brackets of [[Folder/Note#Heading]].
struct NoteLink: Equatable {
    /// Empty for a link to a heading in the same note.
    var name: String
    var heading: String?

    init(_ text: String) {
        let parts = text.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        name = parts[0].trimmingCharacters(in: .whitespaces)
        let rest = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        heading = rest.isEmpty ? nil : rest
    }

    /// The start of the link being typed just before the end of `text`, if there is one:
    /// "see [[Gar" gives 6, the offset of "Gar".
    static func openLink(in text: [UInt16]) -> Int? {
        var i = text.count - 1
        while i > 0 {
            if text[i] == U.rbracket || text[i] == U.pipe || text[i] == U.hash { return nil }
            if text[i] == U.lbracket { return text[i - 1] == U.lbracket ? i + 1 : nil }
            i -= 1
        }
        return nil
    }

    /// The names that match what has been typed, best first.
    static func matches(_ typed: String, in names: [String], limit: Int = 8) -> [String] {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        guard !typed.isEmpty else { return Array(names.prefix(limit)) }
        var starts: [String] = [], contains: [String] = []
        for name in names {
            guard let hit = name.range(of: typed, options: options) else { continue }
            let atStart = hit.lowerBound == name.startIndex || name[name.index(before: hit.lowerBound)] == "/"
            if atStart { starts.append(name) } else { contains.append(name) }
            if starts.count == limit { break }
        }
        return Array((starts + contains).prefix(limit))
    }
}
