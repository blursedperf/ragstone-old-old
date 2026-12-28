#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Text with its marks hidden, and where each unit of it is in what was typed.
struct CellText {
    let string: NSAttributedString
    let places: [Int]
}

/// The styles within a line, which a table's cells have too.
extension Styler {
    struct TextBase {
        var size: CGFloat
        var isMono = false, isBold = false
        /// A task that is checked off.
        var isDone = false
    }

    /// For a link that leads nowhere.
    var missing: [NSAttributedString.Key: Any] {
        [.foregroundColor: theme.color(.missingLink), .underlineStyle: NSUnderlineStyle([.single, .patternDot]).rawValue]
    }

    func attributes(_ r: InlineStyle, _ base: TextBase) -> [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [:]
        // Code is a little smaller, to look the same size as the text around it.
        a[.font] = font(base.isMono || r.contains(.code) ? base.size - 1.5 : base.size, mono: base.isMono || r.contains(.code),
                        bold: base.isBold || r.contains(.bold), italic: r.contains(.italic) || r.contains(.image))
        // Bold and italic have colours of their own, except in headings.
        if !base.isBold, !base.isMono, r.contains(.bold) || r.contains(.italic) { a[.foregroundColor] = theme.color(r.contains(.bold) ? .strong : .emphasis) }
        if r.contains(.code), !base.isMono { a[.foregroundColor] = theme.color(.codeText) }
        if base.isDone { a[.foregroundColor] = theme.color(.secondary) }
        if r.contains(.link) { a[.foregroundColor] = theme.color(.link) }
        if r.contains(.image) { a[.foregroundColor] = theme.color(.secondary) }
        if r.contains(.strike) || base.isDone { a[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if r.contains(.code) { a[.backgroundColor] = theme.color(.codeBackground) }
        if r.contains(.highlight) { a[.backgroundColor] = theme.color(.highlight) }
        return a
    }

    /// A table's cell, given as it is typed. While it is being typed in, its marks show.
    func cell(_ typed: String, isHeading: Bool, _ alignment: MarkdownTable.Alignment?, isTyping: Bool) -> CellText {
        let units = Array(typed.utf16), (styles, links, _) = InlineParser.parse(units)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 2
        paragraph.alignment = switch alignment { case .center: .center; case .right: .right; default: .left }
        let base = TextBase(size: theme.size - 1, isBold: isHeading), text = NSMutableAttributedString(string: typed)
        text.addAttributes([.font: font(base.size, bold: isHeading), .foregroundColor: theme.color(.text), .paragraphStyle: paragraph], range: NSRange(location: 0, length: units.count))
        var i = 0
        while i < styles.count {
            var j = i + 1
            while j < styles.count, styles[j] == styles[i] { j += 1 }
            let range = NSRange(location: i, length: j - i)
            if !styles[i].isEmpty { text.addAttributes(attributes(styles[i], base), range: range) }
            if styles[i].contains(.syntax) { text.addAttribute(.foregroundColor, value: theme.color(.marks), range: range) }
            i = j
        }
        for link in links where !link.isEmbed {
            text.addAttribute(.mdLink, value: LinkMark(link.note, needsCommand: isTyping), range: NSRange(link.range))
            guard !linkExists(link.name) else { continue }
            for i in link.range where !styles[i].contains(.syntax) { text.addAttributes(missing, range: NSRange(location: i, length: 1)) }
        }
        guard !isTyping else { return CellText(string: text, places: Array(units.indices)) }
        for i in units.indices.reversed() where styles[i].contains(.syntax) { text.deleteCharacters(in: NSRange(location: i, length: 1)) }
        return CellText(string: text, places: units.indices.filter { !styles[$0].contains(.syntax) })
    }

    /// Leaves this much height in place of a line, whose own text is not shown.
    func reserve(_ height: CGFloat, for line: Line, in storage: NSTextStorage) {
        let style = NSMutableParagraphStyle()
        (style.minimumLineHeight, style.maximumLineHeight) = (height, height)
        storage.setAttributes([.font: font(1), .foregroundColor: theme.color(.text), .paragraphStyle: style], range: line.range)
        storage.addAttribute(.mdCollapsed, value: true, range: NSRange(location: line.start, length: line.shape.contentLength))
        if line.shape.quoteDepth > 0 { storage.addAttribute(.mdDecoration, value: Decoration(quoteDepth: line.shape.quoteDepth, callout: line.shape.callout), range: line.range) }
    }
}
