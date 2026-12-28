import Foundation

/// A filter as people build one: a property, a test and a value, as in "year is at least 1990". It is saved as an
/// ordinary expression, and read back from one if it can be.
struct DatabaseTest: Equatable {
    /// What a property holds, which decides the tests there are.
    enum Kind: CaseIterable { case text, number, date, list, checkbox, folder, tag, link }
    enum Wants { case text, number, date, days, nothing }

    struct Way: Equatable {
        let id: String, title: String, wants: Wants
        /// The expression, with $R for the property and $V for the value.
        let form: String
        init(_ id: String, _ title: String, _ wants: Wants, _ form: String) { (self.id, self.title, self.wants, self.form) = (id, title, wants, form) }
    }

    /// Empty for an expression written by hand, which is then the value.
    var property: String
    var way: String
    var value = ""

    private static let empty = [Way("empty", "is empty", .nothing, "$R.isEmpty()"), Way("not-empty", "is not empty", .nothing, "!$R.isEmpty()")]

    static func ways(_ kind: Kind) -> [Way] {
        switch kind {
        case .text: [Way("is", "is", .text, "$R == $V"), Way("is-not", "is not", .text, "$R != $V"), Way("contains", "contains", .text, "$R.contains($V)"),
                     Way("not-contains", "does not contain", .text, "!$R.contains($V)"), Way("starts", "starts with", .text, "$R.startsWith($V)"),
                     Way("ends", "ends with", .text, "$R.endsWith($V)")] + empty
        case .number: [("eq", "=", "=="), ("ne", "≠", "!="), ("gt", ">", ">"), ("ge", "≥", ">="), ("lt", "<", "<"), ("le", "≤", "<=")].map { Way($0.0, $0.1, .number, "$R \($0.2) $V") } + empty
        case .date: [Way("on", "is on", .date, "$R >= date($V) && $R < date($V) + \"1d\""), Way("before", "is before", .date, "$R < date($V)"),
                     Way("after", "is after", .date, "$R >= date($V) + \"1d\""), Way("on-or-before", "is on or before", .date, "$R < date($V) + \"1d\""),
                     Way("on-or-after", "is on or after", .date, "$R >= date($V)"), Way("past", "is in the last", .days, "$R >= today() - \"$Vd\" && $R < today() + \"1d\""),
                     Way("next", "is in the next", .days, "$R >= today() && $R <= today() + \"$Vd\""), Way("overdue", "is before today", .nothing, "$R < today()"),
                     Way("today", "is today", .nothing, "$R >= today() && $R < today() + \"1d\"")] + empty
        case .list: [Way("has", "has", .text, "$R.contains($V)"), Way("not-has", "does not have", .text, "!$R.contains($V)")] + empty
        case .checkbox: [Way("checked", "is ticked", .nothing, "$R == true"), Way("unchecked", "is not ticked", .nothing, "$R != true")]
        case .folder: [Way("in", "is in", .text, "file.inFolder($V)"), Way("not-in", "is not in", .text, "!file.inFolder($V)")]
        case .tag: [Way("has-tag", "has", .text, "file.hasTag($V)"), Way("not-tag", "does not have", .text, "!file.hasTag($V)")]
        case .link: [Way("links", "link to", .text, "file.hasLink($V)"), Way("not-links", "do not link to", .text, "!file.hasLink($V)")]
        }
    }

    static func way(_ id: String, _ kind: Kind) -> Way? { ways(kind).first { $0.id == id } }

    /// What a new filter starts with: the test most often wanted.
    static func first(_ kind: Kind) -> Way {
        let id = switch kind { case .text: "contains"; case .date: "on-or-after"; default: ways(kind)[0].id }
        return way(id, kind)!
    }

    /// For what every file has. Nil for a note's own properties, whose kinds come from the notes.
    static func fileKind(_ id: String) -> Kind? {
        switch id {
        case "file.folder": .folder
        case "file.tags": .tag
        case "file.links": .link
        case "file.mtime", "file.ctime": .date
        case "file.size": .number
        case "file.name", "file.path", "file.ext", "file.basename": .text
        default: nil
        }
    }

    // MARK: To and from expressions

    /// The expression, or nil while it still needs a value.
    func expression(_ kind: Kind) -> String? {
        let value = value.trimmingCharacters(in: .whitespaces)
        if property.isEmpty { return value.isEmpty ? nil : value }
        guard let way = Self.way(way, kind) else { return nil }
        let written: String
        switch way.wants {
        case .nothing: written = ""
        case .number:
            guard value.wholeMatch(of: #/-?\d+(\.\d+)?/#) != nil else { return nil }
            written = value
        case .days:
            guard value.wholeMatch(of: #/\d{1,5}/#) != nil else { return nil }
            written = value
        case .date:
            guard Day(value) != nil else { return nil }
            written = Self.quoted(value)
        case .text:
            guard !value.isEmpty else { return nil }
            written = Self.quoted(value)
        }
        let name = Database.own(property).map { "note[\(Self.quoted($0))]" } ?? property
        return Self.fill(way.form, name, written)
    }

    init(property: String, way: String, value: String = "") { (self.property, self.way, self.value) = (property, way, value) }

    /// Reads an expression back, looking first at the tests for the kind its property is.
    init(_ expression: String, kind: (String) -> Kind) {
        self.init(property: "", way: "", value: expression)
        let text = expression.trimmingCharacters(in: .whitespaces)
        guard let found = text.firstMatch(of: #/note\[("(?:[^"\\]|\\.)*")\]|note\.([A-Za-z_$][\w$]*)|file\.([A-Za-z]+)/#) else { return }
        let id: String
        if let name = found.1 { id = "note." + Self.unquoted(name) } else if let name = found.2 { id = "note." + name } else {
            switch found.3! {
            case "inFolder": id = "file.folder"
            case "hasTag": id = "file.tags"
            case "hasLink": id = "file.links"
            default: id = "file." + found.3!
            }
        }
        let own = kind(id)
        for kind in [own] + Kind.allCases.filter({ $0 != own }) {
            for way in Self.ways(kind) {
                // What is on either side of the value, which can be there more than once.
                let parts = way.form.components(separatedBy: "$V").map { $0.replacingOccurrences(of: "$R", with: String(found.0)) }
                guard parts.count > 1 else {
                    if parts[0] == text { self.init(property: id, way: way.id); return }
                    continue
                }
                guard text.hasPrefix(parts[0]), let value = Self.literal(text.dropFirst(parts[0].count), way.wants), parts.joined(separator: value) == text else { continue }
                self.init(property: id, way: way.id, value: value.hasPrefix("\"") ? Self.unquoted(value[...]) : value)
                return
            }
        }
    }

    private static func fill(_ form: String, _ name: String, _ value: String) -> String {
        // The name goes in last, as it could have $V in it.
        form.components(separatedBy: "$R").map { $0.replacingOccurrences(of: "$V", with: value) }.joined(separator: name)
    }

    private static func literal(_ text: Substring, _ wants: Wants) -> String? {
        switch wants {
        case .nothing: nil
        case .text: text.prefixMatch(of: #/"(?:[^"\\]|\\.)*"/#).map { String($0.0) }
        case .date: text.prefixMatch(of: #/"\d{4}-\d{2}-\d{2}"/#).map { String($0.0) }
        case .number: text.prefixMatch(of: #/-?\d+(?:\.\d+)?/#).map { String($0.0) }
        case .days: text.prefixMatch(of: #/\d+/#).map { String($0.0) }
        }
    }

    static func quoted(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
    private static func unquoted(_ s: Substring) -> String { String(s.dropFirst().dropLast().replacing(#/\\(.)/#) { String($0.1) }) }

    // MARK: New notes

    /// The folder and properties a new note needs to pass these. Tests that no one value meets are left alone.
    static func start(_ tests: [DatabaseTest], today: Day) -> (folder: String?, properties: [Property]) {
        var folder: String?, found: [Property] = []
        func set(_ name: String, _ value: Property.Value) { if !found.contains(where: { $0.name == name }) { found.append(Property(name: name, value: value)) } }
        func add(_ name: String, _ item: String) {
            guard let at = found.firstIndex(where: { $0.name == name }) else { return set(name, .list([item])) }
            if case .list(let items) = found[at].value, !items.contains(item) { found[at].value = .list(items + [item]) }
        }
        for test in tests {
            if test.way == "in", test.property == "file.folder" { folder = folder ?? test.value; continue }
            if test.way == "has-tag", test.property == "file.tags" { add("tags", String(test.value.drop { $0 == "#" })); continue }
            guard let name = Database.own(test.property) else { continue }
            switch test.way {
            case "is", "contains", "starts", "ends": set(name, .text(test.value))
            case "on", "on-or-after", "on-or-before": set(name, .date(test.value))
            case "eq", "ge", "le": Double(test.value).map { set(name, .number($0)) }
            case "has": add(name, test.value)
            case "checked": set(name, .checkbox(true))
            case "today": set(name, .date(today.text))
            default: break
            }
        }
        return (folder, found)
    }
}
