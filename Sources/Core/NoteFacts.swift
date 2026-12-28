import Foundation

/// What a note holds that other parts of the app look up: its properties, headings, tags,
/// links and tasks. Lines are counted from 0.
struct NoteFacts: Equatable {
    struct Heading: Equatable { var level: Int; var text: String; var line: Int }
    struct Link: Equatable { var name: String; var heading: String?; var line: Int; var isEmbed: Bool }
    struct Task: Equatable {
        /// What is between the brackets: a space for to do, "x" for done, and others people use.
        var mark: Character
        /// As written, so that dates and other fields in it can be read.
        var text: String
        var line: Int
        var indent: Int
    }

    private(set) var properties: [Property] = []
    private(set) var headings: [Heading] = []
    /// Without "#", each once, as first written.
    private(set) var tags: [String] = []
    private(set) var links: [Link] = []
    private(set) var tasks: [Task] = []

    init(_ units: [UInt16]) {
        let lines = BlockParser.parse(units)
        var seen: Set<String> = []
        func add(tag: String) { if seen.insert(tag.lowercased()).inserted { tags.append(tag) } }

        let front = lines.prefix { $0.shape.kind == .frontMatter }.dropFirst().dropLast()
        properties = PropertyParser.parse(front.map { Self.text(units, $0.start, $0.start + $0.shape.contentLength) })
        for property in properties where ["tags", "tag"].contains(property.name.lowercased()) {
            Self.tags(in: property.value).forEach(add)
        }

        for (n, line) in lines.enumerated() {
            let s = line.shape
            switch s.kind {
            case .code, .fence, .frontMatter, .blank, .rule, .tableDelimiter: continue
            default: break
            }
            let body = Array(units[(line.start + s.bodyStart)..<(line.start + s.contentLength)])
            if let task = Self.task(units, line, body, n) { tasks.append(task) }
            if case .heading(let level) = s.kind {
                headings.append(Heading(level: level, text: Self.headingText(body), line: n))
            }
            guard body.contains(U.lbracket) || body.contains(U.hash) else { continue }
            let (styles, found) = InlineParser.parse(body)
            for link in found {
                links.append(Link(name: link.name, heading: NoteLink(link.target).heading, line: n, isEmbed: link.isEmbed))
            }
            Self.tags(in: body, styles).forEach(add)
        }
    }

    private static func text(_ u: [UInt16], _ lo: Int, _ hi: Int) -> String { String(decoding: u[lo..<hi], as: UTF16.self) }

    /// The heading as it reads, without marks or closing hashes.
    private static func headingText(_ body: [UInt16]) -> String {
        let styles = InlineParser.styles(for: body)
        let plain = String(decoding: body.indices.lazy.filter { !styles[$0].contains(.syntax) }.map { body[$0] }, as: UTF16.self)
        return plain.replacing(#/(^|[ \t]+)\#+[ \t]*$/#, with: "").trimmingCharacters(in: .whitespaces)
    }

    private static func task(_ u: [UInt16], _ line: Line, _ body: [UInt16], _ n: Int) -> Task? {
        let s = line.shape
        if case .task = s.kind {
            let mark = Character(Unicode.Scalar(u[line.start + s.markerStart + 3]) ?? " ")
            return Task(mark: mark, text: String(decoding: body, as: UTF16.self), line: n, indent: s.indentColumns)
        }
        // Marks the editor does not draw as a box yet, such as [/] and [-], and numbered tasks.
        guard s.kind == .bullet || s.kind == .ordered, body.count >= 3, body[0] == U.lbracket, body[2] == U.rbracket,
              body.count == 3 || U.isBlank(body[3]), let mark = Unicode.Scalar(body[1]) else { return nil }
        return Task(mark: Character(mark), text: String(decoding: body.dropFirst(4), as: UTF16.self), line: n, indent: s.indentColumns)
    }

    // MARK: Tags

    private static func tags(in value: Property.Value) -> [String] {
        let written: [String] = switch value {
        case .list(let items): items
        case .text(let text): text.split { $0 == "," || $0.isWhitespace }.map(String.init)
        default: []
        }
        return written.map { $0.hasPrefix("#") ? String($0.dropFirst()) : $0 }.filter { !$0.isEmpty }
    }

    /// Words such as #law/contract, after a space or "(". A number alone, as in #1, is not a tag.
    private static func tags(in body: [UInt16], _ styles: [InlineStyle]) -> [String] {
        var out: [String] = []
        var i = 0
        while i < body.count {
            defer { i += 1 }
            guard body[i] == U.hash, i == 0 || U.isSpace(body[i - 1]) || body[i - 1] == U.lparen,
                  styles[i].isDisjoint(with: [.code, .syntax]) else { continue }
            var end = i + 1, hasLetter = false
            while end < body.count, let isLetter = tagUnit(body[end]) {
                if isLetter { hasLetter = true }
                end += 1
            }
            if hasLetter { out.append(text(body, i + 1, end)) }
            i = max(i, end - 1)
        }
        return out
    }

    /// Nil if a tag cannot hold this. Otherwise, whether it is something other than a digit.
    private static func tagUnit(_ c: UInt16) -> Bool? {
        if c < 128 {
            if U.isDigit(c) { return false }
            return (97...122).contains(c) || (65...90).contains(c) || c == U.underscore || c == U.dash || c == 47 ? true : nil
        }
        guard let properties = Unicode.Scalar(c)?.properties else { return nil }
        if properties.isAlphabetic { return true }
        return properties.numericType != nil ? false : nil
    }
}
