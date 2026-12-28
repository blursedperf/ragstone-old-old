import AppKit

/// What a cell of a database shows, laid out for its width: text, links, chips for a list, or a check box.
struct GridCell {
    struct Piece {
        enum Look { case text, link, chip, box }
        var frame: NSRect, text: NSAttributedString, look: Look
        /// The note a link goes to.
        var link: String?
    }

    static let pad = NSSize(width: 8, height: 6)
    private(set) var pieces: [Piece] = []
    /// With the space above and below it.
    private(set) var height: CGFloat
    private(set) var isOn = false

    /// `lines` is the most it shows. Nil for all of them.
    init(_ value: DataValue, _ id: String, width: CGFloat, lines: Int?, _ theme: Theme) {
        let one = Self.line(theme), room = max(10, width - 2 * Self.pad.width)
        height = one + 2 * Self.pad.height
        if case .flag(let on) = value {
            isOn = on
            pieces = [Piece(frame: NSRect(x: Self.pad.width, y: Self.pad.height + (one - 14) / 2, width: 14, height: 14), text: NSAttributedString(), look: .box)]
            return
        }
        guard !value.isEmpty else { return }
        if case .list(let items) = value { flow(items.map(\.text), id, room, one, lines, theme); return }
        let (text, link) = Self.shown(value, id), isName = id == "file.name"
        let words = Self.text(text, theme, theme.color(isName ? .link : link != nil ? .link : .text), isBold: isName, wraps: lines != 1)
        let size = Self.size(words, width: lines == 1 ? .greatestFiniteMagnitude : room)
        let tall = lines == 1 ? one : min(max(one, size.height), CGFloat(lines ?? 1000) * one)
        pieces = [Piece(frame: NSRect(x: Self.pad.width, y: Self.pad.height, width: min(room, size.width), height: tall), text: words, look: link == nil ? .text : .link, link: link)]
        height = tall + 2 * Self.pad.height
    }

    /// Puts chips one after another, on as many lines as there may be.
    private mutating func flow(_ items: [String], _ id: String, _ room: CGFloat, _ one: CGFloat, _ lines: Int?, _ theme: Theme) {
        var x: CGFloat = 0, line = 0
        for item in items.prefix(200) {
            let (text, link) = Self.shown(.text(item), id)
            let words = Self.text(text, theme, theme.color(link == nil ? .text : .link)), wide = min(room, Self.size(words, width: .greatestFiniteMagnitude).width + 12)
            if x > 0, x + wide > room {
                guard line + 1 < lines ?? .max else {
                    // No room for the rest.
                    let more = Self.text("…", theme, theme.color(.secondary))
                    pieces.append(Piece(frame: NSRect(x: Self.pad.width + min(x, room - 10), y: Self.pad.height + CGFloat(line) * (one + 4), width: 12, height: one), text: more, look: .text))
                    break
                }
                (x, line) = (0, line + 1)
            }
            pieces.append(Piece(frame: NSRect(x: Self.pad.width + x, y: Self.pad.height + CGFloat(line) * (one + 4), width: wide, height: one), text: words, look: .chip, link: link))
            x += wide + 4
        }
        height = CGFloat(line + 1) * (one + 4) - 4 + 2 * Self.pad.height
    }

    func draw(at origin: NSPoint, _ theme: Theme) {
        for piece in pieces {
            let box = piece.frame.offsetBy(dx: origin.x, dy: origin.y)
            switch piece.look {
            case .box:
                PlannerLook.draw(symbol: isOn ? "checkmark.square.fill" : "square", in: box, size: 13, theme.color(isOn ? .accent : .secondary))
            case .chip:
                theme.blend(.accent, 0.14, into: .background).setFill()
                NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
                piece.text.draw(with: box.insetBy(dx: 6, dy: 0), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            case .text, .link:
                piece.text.draw(with: box, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            }
        }
    }

    // MARK: Text

    static func line(_ theme: Theme) -> CGFloat { size(text("Xg", theme, .black), width: 1000).height }

    static func text(_ s: String, _ theme: Theme, _ color: NSColor, isBold: Bool = false, wraps: Bool = false) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = wraps ? .byWordWrapping : .byTruncatingTail
        // Without wrapping, a value of several lines shows as one.
        let s = wraps ? String(s.prefix(5000)) : s.prefix(500).split(whereSeparator: \.isNewline).joined(separator: " ")
        return NSAttributedString(string: s, attributes: [.font: theme.font(theme.size - 2, mono: false, bold: isBold, italic: false), .foregroundColor: color, .paragraphStyle: style])
    }

    static func size(_ text: NSAttributedString, width: CGFloat) -> NSSize {
        let size = text.boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin]).size
        return NSSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
    }

    /// A value as people read it, and the note it links to.
    static func shown(_ value: DataValue, _ id: String) -> (text: String, link: String?) {
        switch value {
        case .time(let date): return (Day.today(date).name, nil)
        case .number(let n) where id == "file.size": return (ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file), nil)
        case .text(let s):
            if id == "file.tags" { return ("#" + s, nil) }
            if id == "file.links" { return (FolderMap.name(s), s) }
            if id.hasPrefix("file.") { return (s, nil) }
            if let link = link(s) { return (DataValue.shown(s), link) }
            if case .date = PropertyParser.scalar(s), let day = Day(String(s.prefix(10))) { return (day.name + (s.count > 10 ? " " + s.dropFirst(11).prefix(5) : ""), nil) }
            return (s, nil)
        default: return (value.text, nil)
        }
    }

    /// The note named by text that is nothing but a link.
    private static func link(_ s: String) -> String? {
        let s = s.trimmingCharacters(in: .whitespaces)
        guard s.hasPrefix("[["), s.hasSuffix("]]"), s.count > 4 else { return nil }
        let name = s.dropFirst(2).dropLast(2).prefix { !"|#]".contains($0) }.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }
}
