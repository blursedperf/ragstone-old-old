import Foundation

/// Where a link leads: what is written in [[Folder/Note#Heading]] or [label](Folder/Note.md#Heading).
struct NoteLink: Hashable {
    /// Empty for a link to a heading in the same note.
    var name: String
    var heading: String?

    init(name: String, heading: String?) { (self.name, self.heading) = (name, heading) }

    init(_ text: String) {
        let parts = text.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        name = parts[0].trimmingCharacters(in: .whitespaces)
        let rest = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        heading = rest.isEmpty ? nil : rest
    }

    /// Whether [label](address) is for a note or another file Ragstone opens. Web and mail
    /// addresses, folders and files of other kinds are not.
    static func canLead(to address: String) -> Bool {
        guard !address.contains(":"), !address.hasSuffix("/"), !address.hasPrefix("//") else { return false }
        let ext = (address as NSString).pathExtension
        // "v1.2" and "Smith v. Jones" have no extension: their notes are named without one.
        return FileKind(ext: ext) != nil || ext.contains(" ") || !ext.contains(where: \.isLetter)
    }

    /// Whether the link's heading is this one, as it reads or as web pages write it: "my-heading".
    static func matches(heading: String, _ shown: String) -> Bool {
        let shown = shown.trimmingCharacters(in: .whitespaces)
        if shown.caseInsensitiveCompare(heading) == .orderedSame { return true }
        let slug = shown.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == " " }
        return slug.replacing(" ", with: "-") == heading.lowercased()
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
