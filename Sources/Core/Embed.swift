import Foundation

enum FileKind: Equatable {
    /// In the order they are tried when a link leaves its extension out.
    static let noteExtensions = ["md", "markdown", "txt", "mdown", "mkd"]

    case note, pdf, audio, video, database

    init?(_ url: URL) { self.init(ext: url.pathExtension) }

    init?(ext: String) {
        switch ext.lowercased() {
        case "md", "markdown", "mdown", "mkd", "txt": self = .note
        case "pdf": self = .pdf
        case "mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac": self = .audio
        case "mp4", "m4v", "mov": self = .video
        case "base": self = .database
        default: return nil
        }
    }

    /// Whether it is known by its name alone, without the extension.
    var isTitled: Bool { self == .note || self == .database }
}

/// A line that holds nothing but a link to a PDF, audio or video file, or a database:
/// ![[Plan.pdf]], ![[Plan.pdf#page=3]], ![Label](files/clip.mp4) or ![[Cases.base#To review]]
struct Embed: Equatable {
    var target: String
    var page: Int?
    /// The view of a database.
    var view: String?
    var kind: FileKind

    static func parse(_ line: ArraySlice<UInt16>) -> Embed? {
        guard line.count > 6, line.count < 2_000, line.starts(with: [33, 91]) else { return nil } // ![
        let s = String(decoding: line, as: UTF16.self).trimmingCharacters(in: .whitespaces)
        var target: String
        if s.hasPrefix("![["), s.hasSuffix("]]") {
            let inner = s.dropFirst(3).dropLast(2)
            guard !inner.contains("]]"), !inner.contains("[[") else { return nil }
            target = String(inner.prefix { $0 != "|" })
        } else {
            guard s.hasSuffix(")"), let open = s.range(of: "](") else { return nil }
            target = String(s[open.upperBound...].dropLast())
            var depth = 0
            for c in target {
                if c == "(" { depth += 1 } else if c == ")" { depth -= 1 }
                if depth < 0 { return nil }
            }
            if target.hasSuffix("\""), let title = target.range(of: " \"") { target = String(target[..<title.lowerBound]) }
            if target.hasPrefix("<"), target.hasSuffix(">") { target = String(target.dropFirst().dropLast()) }
            target = target.removingPercentEncoding ?? target
        }
        var page: Int?
        if let mark = target.range(of: "#page=", options: .backwards) {
            page = Int(target[mark.upperBound...])
            target = String(target[..<mark.lowerBound])
        }
        var view: String?
        if let mark = target.range(of: ".base#", options: .caseInsensitive) {
            view = String(target[mark.upperBound...]).trimmingCharacters(in: .whitespaces)
            target = String(target[..<mark.upperBound].dropLast())
        }
        target = target.trimmingCharacters(in: .whitespaces)
        guard !target.isEmpty, !target.contains("://"), !target.contains("\0"), !target.hasPrefix("/"),
              let kind = FileKind(ext: (target as NSString).pathExtension), kind != .note else { return nil }
        return Embed(target: target, page: page, view: view, kind: kind)
    }

    /// The Markdown for a file, given its path from the notes folder.
    static func markdown(for path: String) -> String {
        guard path.contains(where: { "[]|#^".contains($0) }) else { return "![[\(path)]]" }
        return "![](\(encoded(path)))"
    }

    static func encoded(_ path: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "/-_.~")
        return path.addingPercentEncoding(withAllowedCharacters: allowed) ?? path
    }
}
