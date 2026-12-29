import Foundation

/// Something the / menu puts in a note.
struct SlashItem: Equatable {
    enum Kind: Equatable {
        /// Turns the line into that kind of line, keeping its text.
        case line(String)
        /// Goes on lines of its own.
        case block(String)
        /// Goes in at the caret.
        case inline(String)
        case table(columns: Int, rows: Int)
        case file, property, footnote
        /// A new one, in a file or in the note itself.
        case newDatabase(isBlock: Bool)
        /// One to embed, by its path.
        case database(String)
        /// A note to put in, by its path.
        case template(String)
    }

    let id: String, name: String, symbol: String, hint: String, kind: Kind
    var aliases: [String] = []

    init(_ id: String, _ name: String, _ symbol: String, _ hint: String, _ kind: Kind, _ aliases: String...) {
        (self.id, self.name, self.symbol, self.hint, self.kind, self.aliases) = (id, name, symbol, hint, kind, aliases)
    }
}

/// The / menu, as in Reedlight: "/" at the start of a line or after a space, then a few letters to find something.
enum SlashMenu {
    /// Where the caret goes in what is put in. Without one, it goes to the end.
    static let caret: Character = "\u{2038}"

    static func items(today: Date = Date()) -> [SlashItem] {
        let date = today.formatted(Date.FormatStyle(locale: Locale(identifier: "en_AU")).day().month(.wide).year())
        return [
            SlashItem("h1", "Heading 1", "textformat.size.larger", "#", .line("# "), "h1", "title"),
            SlashItem("h2", "Heading 2", "textformat.size", "##", .line("## "), "h2", "section"),
            SlashItem("h3", "Heading 3", "textformat.size.smaller", "###", .line("### "), "h3", "subsection"),
            SlashItem("bullet", "Bulleted list", "list.bullet", "-", .line("- "), "ul", "bullets", "unordered"),
            SlashItem("numbered", "Numbered list", "list.number", "1.", .line("1. "), "ol", "ordered", "numbers"),
            SlashItem("task", "Task", "checkmark.square", "- [ ]", .line("- [ ] "), "todo", "checkbox", "checklist"),
            SlashItem("table", "Table", "tablecells", "3 × 2", .table(columns: 3, rows: 2), "grid", "columns"),
            SlashItem("table2", "Table, two columns", "tablecells", "2 × 3", .table(columns: 2, rows: 3), "grid", "compare", "versus"),
            SlashItem("callout", "Callout", "info.circle", "[!note]", .line("> [!note] "), "note", "box", "admonition"),
            SlashItem("tip", "Tip callout", "lightbulb", "[!tip]", .line("> [!tip] "), "hint", "important"),
            SlashItem("question", "Question callout", "questionmark.circle", "[!question]", .line("> [!question] "), "help", "faq"),
            SlashItem("warning", "Warning callout", "exclamationmark.triangle", "[!warning]", .line("> [!warning] "), "caution", "attention"),
            SlashItem("danger", "Danger callout", "bolt", "[!danger]", .line("> [!danger] "), "error"),
            SlashItem("example", "Example callout", "list.bullet.rectangle", "[!example]", .line("> [!example] ")),
            SlashItem("quote", "Quote", "text.quote", ">", .line("> "), "blockquote", "excerpt"),
            SlashItem("code", "Code block", "curlybraces", "```", .block("```\n\(caret)\n```"), "fence", "pre"),
            SlashItem("divider", "Divider", "minus", "---", .block("---\n"), "hr", "rule", "line", "separator"),
            SlashItem("link", "Link to a note", "link", "[[", .inline("[[\(caret)]]"), "wikilink", "reference"),
            SlashItem("footnote", "Footnote", "textformat.superscript", "[^1]", .footnote, "citation", "note", "reference"),
            SlashItem("embed", "Embed a file", "paperclip", "Choose…", .file, "attachment", "audio", "video", "pdf", "recording"),
            SlashItem("database", "Database", "tablecells.badge.ellipsis", "Name…", .newDatabase(isBlock: false), "base", "kanban", "board", "notes"),
            SlashItem("database-block", "Database written in this note", "tablecells.badge.ellipsis", "```base", .newDatabase(isBlock: true), "base", "kanban"),
            SlashItem("property", "Add property", "list.bullet.indent", "Name and value", .property, "properties", "yaml", "frontmatter", "metadata"),
            SlashItem("highlight", "Highlight", "highlighter", "==", .inline("==\(caret)=="), "mark"),
            SlashItem("date", "Today’s date", "calendar", date, .inline(date), "today", "now"),
            SlashItem("case-brief", "Case brief", "building.columns", "Facts … Obiter", .block("## Facts\n\n\(caret)\n\n## Issues\n\n## Held\n\n## Ratio\n\n## Obiter\n"), "facts", "ratio", "case"),
            SlashItem("irac", "IRAC answer", "list.clipboard", "Issue … Conclusion", .block("## Issue\n\n\(caret)\n\n## Rule\n\n## Application\n\n## Conclusion\n"), "problem question", "issue rule", "answer"),
        ]
    }

    /// The templates in a folder, by name.
    static func templates(_ paths: [String]) -> [SlashItem] {
        paths.map { SlashItem("template:" + $0, (($0 as NSString).lastPathComponent as NSString).deletingPathExtension, "doc.text", "Template", .template($0), "template") }
    }

    /// The databases in a folder, by name.
    static func databases(_ paths: [String]) -> [SlashItem] {
        paths.map { SlashItem("base:" + $0, (($0 as NSString).lastPathComponent as NSString).deletingPathExtension, "tablecells", "Database", .database($0), "database", "embed a database") }
    }

    /// What has been typed after a "/" before the caret, and where that "/" is. Nil in the middle of a word ("and/or"),
    /// after "/ ", and in code.
    static func query(in before: String) -> (start: Int, text: String)? {
        guard let slash = before.lastIndex(of: "/") else { return nil }
        let head = before[..<slash], text = before[before.index(after: slash)...]
        guard head.last?.isWhitespace != false, text.count <= 24, text.first != " ", text.allSatisfy({ $0.isLetter || $0.isNumber || $0 == " " }),
              head.filter({ $0 == "`" }).count.isMultiple(of: 2) else { return nil }
        return (head.utf16.count, String(text))
    }

    /// Those that fit, best first: a name that starts that way, then a word that does, then looser fits.
    static func matches(_ typed: String, in all: [SlashItem] = items()) -> [SlashItem] {
        let q = typed.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return all }
        let scored = all.enumerated().compactMap { n, item -> (item: SlashItem, score: Double, n: Int)? in
            let names = [item.name] + item.aliases
            if item.name.lowercased().hasPrefix(q) { return (item, 3000, n) }
            if names.contains(where: { $0.lowercased().split { " ,".contains($0) }.contains { $0.hasPrefix(q) } }) { return (item, 2000, n) }
            return WordMatch.score(q, anyOf: names).map { (item, $0, n) }
        }
        return sized(q) + scored.sorted { $0.score != $1.score ? $0.score > $1.score : $0.n < $1.n }.map(\.item)
    }

    /// "/table 4x5" and "/table 4 5" are tables of that size.
    private static func sized(_ q: String) -> [SlashItem] {
        guard let m = q.wholeMatch(of: #/(?:table|grid|t) +(\d{1,2}) *[x ] *(\d{1,2})/#), let c = Int(m.1), let r = Int(m.2) else { return [] }
        let columns = min(max(c, 1), 12), rows = min(max(r, 1), 50)
        return [SlashItem("table:custom", "Table (\(columns) × \(rows))", "tablecells", "\(columns) × \(rows)", .table(columns: columns, rows: rows))]
    }

    /// The line with the item in place of what was typed from `start` to `caret`, and where the caret goes in it.
    static func applied(_ kind: SlashItem.Kind, to line: String, from start: Int, to end: Int) -> (line: String, caret: Int) {
        let units = Array(line.utf16)
        func text(_ part: ArraySlice<UInt16>) -> String { String(decoding: part, as: UTF16.self) }
        let before = text(units[..<start]), after = text(units[end...])
        let trimmed = String(before.reversed().drop(while: \.isWhitespace).reversed())
        func placed(_ head: String, _ new: String, _ tail: String) -> (String, Int) {
            let parts = new.split(separator: caret, maxSplits: 1, omittingEmptySubsequences: false)
            return (head + parts.joined() + tail, (head + parts[0]).utf16.count)
        }
        switch kind {
        case .inline(let new): return placed(before, new, after)
        case .line(let new):
            // Marks it has already, of a list, quote or heading, make way.
            let shape = BlockParser.parse(Array(before.utf16))[0].shape, marks = shape.bodyStart + shape.calloutLength
            let indent = String(before.prefix { $0 == " " || $0 == "\t" })
            var rest = text(units[min(marks, start)..<start])
            if after.isEmpty { rest = String(rest.reversed().drop(while: \.isWhitespace).reversed()) }
            return (indent + new + rest + after, (indent + new + rest).utf16.count)
        case .block(let new):
            let tail = after.drop(while: \.isWhitespace)
            return placed(trimmed.isEmpty ? before : trimmed + "\n\n", new, tail.isEmpty ? "" : "\n\n" + tail)
        case .footnote:
            // The space typed before the / is not left behind.
            let head = after.first?.isWhitespace != false && !trimmed.isEmpty ? trimmed : before
            return (head + after, head.utf16.count)
        case .table, .file, .property, .template, .newDatabase, .database: return (trimmed.isEmpty || !after.isEmpty ? before + after : trimmed, trimmed.isEmpty || !after.isEmpty ? start : trimmed.utf16.count)
        }
    }
}
