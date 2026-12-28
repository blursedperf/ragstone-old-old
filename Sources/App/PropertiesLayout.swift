import AppKit

/// Where everything in the box of properties goes, and the text in it.
struct PropertiesLayout {
    struct Chip { var frame: NSRect, text: NSAttributedString; var cross: NSRect { NSRect(x: frame.maxX - 19, y: frame.midY - 8, width: 16, height: 16) } }
    struct Row {
        var frame = NSRect.zero, icon = NSRect.zero, name = NSRect.zero, value = NSRect.zero
        /// Where the value is typed, and drawn when it is not.
        var field = NSRect.zero
        var nameText = NSAttributedString(), valueText = NSAttributedString()
        var chips: [Chip] = []
        /// The kinds to choose from, for a new property.
        var kinds: [(frame: NSRect, kind: PropertyKind)] = []
    }
    /// What goes in a row.
    struct Content { var name: String, value: Property.Value, kind: PropertyKind, isChoosing = false, typing: (isName: Bool, text: String)? = nil }

    static let header: CGFloat = 30, foot: CGFloat = 30
    private static let pad = NSSize(width: 8, height: 6), icon: CGFloat = 26

    private(set) var rows: [Row] = []
    private(set) var add = NSRect.zero, yaml = NSRect.zero, headerFrame = NSRect.zero
    private(set) var height: CGFloat = 0, divider: CGFloat = 0
    let width: CGFloat

    init(_ contents: [Content], width: CGFloat, isCollapsed: Bool, _ theme: Theme) {
        self.width = width
        headerFrame = NSRect(x: 0, y: 0, width: width, height: Self.header)
        yaml = NSRect(x: width - 32, y: 3, width: 26, height: 24)
        guard !isCollapsed else { height = Self.header; return }
        func text(_ s: String, _ color: ThemeColor) -> NSAttributedString { Self.text(s, theme.color(color), theme) }
        let names = contents.map { text($0.typing?.isName == true ? $0.typing!.text : $0.name, .secondary) }
        let widest = names.map { CellStack($0, width: .greatestFiniteMagnitude).size.width.rounded(.up) }.max() ?? 0
        divider = min(max(widest + Self.icon + 2 * Self.pad.width + 6, 130), (width / 2).rounded())
        let one = CellStack(text("X", .text), width: 100).size.height.rounded(.up)
        var y = Self.header
        for (content, name) in zip(contents, names) {
            var row = Row(nameText: name)
            let nameWidth = divider - Self.icon - 2 * Self.pad.width, left = divider + Self.pad.width, room = width - left - Self.pad.width
            let nameHeight = max(one, CellStack(name, width: nameWidth).size.height.rounded(.up))
            var valueHeight = one
            let top = y + Self.pad.height
            if content.isChoosing {
                var x = left
                for kind in PropertyKind.allCases {
                    let w = text(kind.name, .text).size().width.rounded(.up) + 34
                    if x + w > left + room, x > left { (x, valueHeight) = (left, valueHeight + one + 6) }
                    row.kinds.append((NSRect(x: x, y: top + valueHeight - one - 2, width: w, height: one + 4), kind))
                    x += w + 4
                }
            } else if content.kind == .list, case let items = Self.items(content.value) {
                var x = left, line = top
                for item in items {
                    let label = text(item, .text), w = min(label.size().width.rounded(.up) + 28, room)
                    if x + w > left + room, x > left { (x, line) = (left, line + one + 6) }
                    row.chips.append(Chip(frame: NSRect(x: x, y: line - 1, width: w, height: one + 2), text: label))
                    x += w + 5
                }
                if let typing = content.typing, !typing.isName {
                    let needed = max(90, text(typing.text, .text).size().width + 12)
                    if x + needed > left + room, x > left { (x, line) = (left, line + one + 6) }
                }
                row.field = NSRect(x: x, y: line, width: max(20, left + room - x), height: one)
                if items.isEmpty { row.valueText = text("Empty", .faint) }
                if let typing = content.typing, !typing.isName { row.field.size.height = max(one, CellStack(text(typing.text, .text), width: row.field.width).size.height.rounded(.up)) }
                valueHeight = row.field.maxY - top
            } else {
                let typed = content.typing.flatMap { $0.isName ? nil : $0.text }
                let shown = typed ?? Self.shown(content.value)
                row.valueText = shown.isEmpty && typed == nil ? text("Empty", .faint) : text(shown, .text)
                valueHeight = max(one, CellStack(row.valueText, width: room).size.height.rounded(.up))
                row.field = NSRect(x: left, y: top, width: room, height: valueHeight)
            }
            let h = max(nameHeight, valueHeight) + 2 * Self.pad.height
            row.frame = NSRect(x: 0, y: y, width: width, height: h)
            row.icon = NSRect(x: 4, y: top + (one - 22) / 2, width: 24, height: 22)
            row.name = NSRect(x: Self.icon + Self.pad.width, y: top, width: nameWidth, height: nameHeight)
            row.value = NSRect(x: divider, y: y, width: width - divider, height: h)
            rows.append(row)
            y += h
        }
        add = NSRect(x: 0, y: y, width: width, height: Self.foot)
        height = y + Self.foot
    }

    static func text(_ s: String, _ color: NSColor, _ theme: Theme) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 1
        return NSAttributedString(string: s, attributes: [.font: theme.font(theme.size - 2, mono: false, bold: false, italic: false), .foregroundColor: color, .paragraphStyle: style])
    }

    static func items(_ value: Property.Value) -> [String] { if case .list(let items) = value { items } else { [] } }

    /// A day as people write it.
    private static func shown(_ value: Property.Value) -> String {
        if case .date(let s) = value, let day = Day(s) { return day.name }
        return value.typed
    }
}
