import Foundation

/// Notes to start others from. {{title}}, {{date}}, {{time}}, {{day}}, {{yesterday}} and {{tomorrow}} are filled in,
/// {{date:D MMMM YYYY}} is written that way, and {{cursor}} is where the caret goes.
enum Template {
    static let folder = "Templates"

    /// Fills in the names, leaving any it does not know. The first {{cursor}} becomes the mark the / menu uses.
    static func filled(_ text: String, title: String, day: Day = .today(), now: Date = Date(), days: DatePattern = DatePattern("YYYY-MM-DD")) -> String {
        let clock = Calendar.current.dateComponents([.hour, .minute, .second], from: now), time = clock.hour! * 3600 + clock.minute! * 60 + clock.second!
        var hasCursor = false
        return text.replacing(#/\{\{\s*(\w+)(?::([^}]*))?\s*\}\}/#) { match -> String in
            let format = match.2.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 }
            func near(_ by: Int) -> String { format.map { DatePattern($0).text(day + by) } ?? String(days.text(day + by).split(separator: "/").last ?? "") }
            switch match.1.lowercased() {
            case "title": return title
            case "date": return DatePattern(format ?? "YYYY-MM-DD").text(day, time: time)
            case "time": return DatePattern(format ?? "HH:mm").text(day, time: time)
            case "day": return day.fullName
            case "yesterday": return near(-1)
            case "tomorrow": return near(1)
            case "cursor":
                defer { hasCursor = true }
                return hasCursor ? "" : String(SlashMenu.caret)
            default: return String(match.0)
            }
        }
    }

    /// The text without the caret's mark, and where that was.
    static func placed(_ text: String) -> (text: String, caret: Int?) {
        guard let at = text.firstIndex(of: SlashMenu.caret) else { return (text, nil) }
        return (text.filter { $0 != SlashMenu.caret }, text[..<at].utf16.count)
    }

    /// Its properties, if it has any, and what follows them.
    static func split(_ text: String) -> (properties: PropertyBlock?, body: String) {
        let units = Array(text.utf16), front = BlockParser.parse(units).prefix { $0.shape.kind == .frontMatter }
        guard front.count >= 2, let last = front.last else { return (nil, text) }
        let lines = front.dropFirst().dropLast().map { String(decoding: units[$0.start..<($0.start + $0.shape.contentLength)], as: UTF16.self) }
        let body = String(decoding: units[(last.start + last.shape.contentLength)...], as: UTF16.self)
        return (PropertyBlock(lines), String(body.drop(while: \.isNewline)))
    }

    /// Those that come with Ragstone, for new notes.
    static let builtIn: [(name: String, text: String)] = [
        ("Case brief", "---\ntype: case-brief\n---\n\n# {{title}}\n\n## Facts\n\n{{cursor}}\n\n## Issues\n\n## Held\n\n## Ratio\n\n## Obiter\n"),
        ("Statute section", "# {{title}}\n\n## Provision\n\n{{cursor}}\n\n## Elements\n\n## Key cases\n\n## Exceptions\n"),
        ("Principle", "# {{title}}\n\n## Rule\n\n{{cursor}}\n\n## Authority\n\n## Application\n"),
        ("Lecture note", "# {{title}}\n\n## Key points\n\n- {{cursor}}\n\n## Authorities\n\n## Questions\n"),
        ("Exam issue (IRAC)", "# {{title}}\n\n## Issue\n\n{{cursor}}\n\n## Rule\n\n## Application\n\n## Conclusion\n"),
    ]
}
