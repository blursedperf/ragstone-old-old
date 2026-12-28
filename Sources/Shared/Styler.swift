#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension NSAttributedString.Key {
    /// Characters that take no space and are not drawn.
    static let mdHidden = NSAttributedString.Key("md.hidden")
    /// As above, for the start of a line, or a whole line, where the line itself must remain.
    static let mdCollapsed = NSAttributedString.Key("md.collapsed")
    /// A String drawn in place of the character.
    static let mdSubstitute = NSAttributedString.Key("md.substitute")
    /// A Decoration drawn behind the line.
    static let mdDecoration = NSAttributedString.Key("md.decoration")
    /// Marks a check box that can be clicked.
    static let mdCheckbox = NSAttributedString.Key("md.checkbox")
    /// A LinkMark on text that leads to another note.
    static let mdLink = NSAttributedString.Key("md.link")
}

final class Decoration: NSObject {
    let code: Bool, rule: Bool, quoteDepth: Int, callout: Callout?
    init(code: Bool = false, rule: Bool = false, quoteDepth: Int = 0, callout: Callout? = nil) {
        self.callout = callout
        self.code = code
        self.rule = rule
        self.quoteDepth = quoteDepth
    }
    override func isEqual(_ other: Any?) -> Bool {
        guard let o = other as? Decoration else { return false }
        return o.code == code && o.rule == rule && o.quoteDepth == quoteDepth && o.callout == callout
    }
    override var hash: Int { quoteDepth * 4 + (code ? 1 : 0) + (rule ? 2 : 0) }
}

final class LinkMark: NSObject {
    let target: NoteLink
    /// In a link being edited a plain click places the caret, so following needs Command.
    let needsCommand: Bool
    init(_ target: NoteLink, needsCommand: Bool) {
        self.target = target
        self.needsCommand = needsCommand
    }
}

/// Turns parsed lines into text attributes.
final class Styler {
    static let quoteStep: CGFloat = 18
    /// Heading sizes, as multiples of the body size.
    private static let headingScale: [CGFloat] = [1.87, 1.53, 1.27, 1.13, 1, 1]
    private static let indentUnit: CGFloat = 8

    /// Space to leave under a line for the file embedded there.
    var embedHeight: (Embed) -> CGFloat = { _ in 0 }

    private static func box(_ state: TaskState) -> String {
        switch state {
        case .open: "☐"
        case .inProgress: "⧄"
        case .done: "☑"
        case .cancelled: "☒"
        }
    }

    static func embed(_ line: Line, _ u: [UInt16]) -> Embed? {
        guard line.shape.kind == .paragraph, line.shape.quoteDepth == 0 else { return nil }
        return Embed.parse(u[(line.start + line.shape.markerStart)..<(line.start + line.shape.contentLength)])
    }

    /// Given the name a link is written with.
    var linkExists: (String) -> Bool = { _ in true }
    let theme = Theme.current

    private struct FontKey: Hashable { var size: CGFloat; var mono, bold, italic: Bool }
    private var fonts: [FontKey: NSFont] = [:]
    private let boxFont = NSFont(name: "Apple Symbols", size: 20 * Appearance.textScale) ?? .systemFont(ofSize: 18 * Appearance.textScale)

    var baseAttributes: [NSAttributedString.Key: Any] {
        [.font: font(theme.size), .foregroundColor: theme.color(.text), .paragraphStyle: paragraph()]
    }

    func font(_ size: CGFloat, mono: Bool = false, bold: Bool = false, italic: Bool = false) -> NSFont {
        let key = FontKey(size: size, mono: mono, bold: bold, italic: italic)
        if let hit = fonts[key] { return hit }
        let f = theme.font(size, mono: mono, bold: bold, italic: italic)
        fonts[key] = f
        return f
    }

    private func paragraph(before: CGFloat = 0, after: CGFloat = 5, first: CGFloat = 0, head: CGFloat = 0) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = theme.lineSpacing
        p.paragraphSpacingBefore = before
        p.paragraphSpacing = after
        p.firstLineHeadIndent = first
        p.headIndent = head
        p.defaultTabInterval = Self.indentUnit * 4
        p.tabStops = []
        return p
    }

    func width(_ s: String, _ f: NSFont) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: f]).width
    }

    /// `shown` has the parts of the line whose marks show, from Reveal.
    func apply(_ line: Line, text u: [UInt16], showing shown: Set<Range<Int>>, to storage: NSTextStorage) {
        guard line.shape.length > 0 else { return }
        let s = line.shape
        func range(_ lo: Int, _ hi: Int) -> NSRange { NSRange(location: line.start + lo, length: hi - lo) }
        // Null glyphs that begin a line are laid out at the end of the line above, which
        // then costs this line its first-line indent. So those are collapsed instead.
        var leading = 0
        let hasMarker = shown.contains(Reveal.marker(s)), isWhole = shown.contains(Reveal.whole(s))
        func syntax(_ lo: Int, _ hi: Int, shows: Bool) {
            guard hi > lo else { return }
            if shows {
                storage.addAttribute(.foregroundColor, value: theme.color(.marks), range: range(lo, hi))
            } else if lo == leading {
                storage.addAttribute(.mdCollapsed, value: true, range: range(lo, hi))
                leading = hi
            } else {
                storage.addAttribute(.mdHidden, value: true, range: range(lo, hi))
            }
        }

        /// With a title, the kind is hidden. Without one it is the title, with a capital.
        func styleCallout(_ s: LineShape, shows: Bool) {
            let part = Reveal.callout(s), end = u[(line.start + part.lowerBound)...].firstIndex(of: U.rbracket)! - line.start
            guard !shows, part.upperBound == s.contentLength else { return syntax(part.lowerBound, part.upperBound, shows: shows) }
            syntax(part.lowerBound, part.lowerBound + 2, shows: false)
            syntax(end, part.upperBound, shows: false)
            let first = part.lowerBound + 2, letter = String(decoding: [u[line.start + first]], as: UTF16.self).uppercased()
            storage.addAttribute(.mdSubstitute, value: letter, range: range(first, first + 1))
        }

        var size = theme.size
        var bold = false, mono = false
        var color = theme.color(s.quoteDepth > 0 && s.callout == nil ? .secondary : .text)
        let quoteIndent = CGFloat(s.quoteDepth) * Self.quoteStep
        var style = paragraph(after: s.quoteDepth > 0 ? 0 : 5, first: quoteIndent, head: quoteIndent)
        var inline = true
        var code = false

        switch s.kind {
        case .heading(let level):
            size = (theme.size * Self.headingScale[level - 1]).rounded()
            bold = true
            color = theme.color(.heading(level))
            style = paragraph(before: line.start == 0 ? 0 : size * 0.3, after: 6, first: quoteIndent, head: quoteIndent)
        case .bullet, .ordered, .task:
            let marker = String(decoding: u[(line.start + s.markerStart)..<(line.start + s.bodyStart)], as: UTF16.self)
            var w = width(marker, font(size))
            if !hasMarker {
                if s.kind == .bullet { w = width("• ", font(size)) }
                if case .task = s.kind {
                    let number = String(marker.dropLast(4))
                    w = (number.count > 2 ? width(number, font(size)) : 0) + width("☐", boxFont) + width(" ", font(size))
                }
            }
            style = paragraph(after: 3, first: quoteIndent, head: quoteIndent + CGFloat(s.indentColumns) * Self.indentUnit + w)
        case .code, .fence:
            mono = true
            inline = false
            code = true
            color = theme.color(.codeText)
            style = paragraph(after: 0, first: quoteIndent + 10, head: quoteIndent + 10)
        case .frontMatter:
            mono = true
            inline = false
            color = theme.color(.secondary)
            style = paragraph(after: 0)
        case .tableRow, .tableDelimiter:
            mono = true
            style = paragraph(after: 0, first: quoteIndent, head: quoteIndent)
        case .rule:
            inline = false
        case .paragraph:
            if let embed = Self.embed(line, u) { style = paragraph(after: embedHeight(embed) + 14) }
            if s.calloutLength > 0, let callout = s.callout {
                (bold, color) = (true, callout.color)
                style = paragraph(before: 4, after: 2, first: quoteIndent, head: quoteIndent)
            }
        case .blank:
            break
        }

        let textSize = mono ? size - 1.5 : size
        storage.setAttributes([.font: font(textSize, mono: mono, bold: bold), .foregroundColor: color, .paragraphStyle: style],
                              range: line.range)
        let isRule = s.kind == .rule && !isWhole
        if code || isRule || s.quoteDepth > 0 {
            storage.addAttribute(.mdDecoration, value: Decoration(code: code, rule: isRule, quoteDepth: s.quoteDepth, callout: s.callout), range: line.range)
        }

        syntax(0, s.quoteLength, shows: shown.contains(0..<s.quoteLength))
        if s.calloutLength > 0 { styleCallout(s, shows: shown.contains(Reveal.callout(s))) }

        switch s.kind {
        case .heading:
            // A heading with no text yet keeps its marks, so that the line is not empty.
            if s.bodyStart < s.contentLength { syntax(s.markerStart, s.bodyStart, shows: hasMarker) }
        case .rule, .fence:
            if isWhole {
                storage.addAttribute(.foregroundColor, value: theme.color(.marks), range: range(s.quoteLength, s.contentLength))
            } else {
                storage.addAttribute(.mdCollapsed, value: true, range: range(s.quoteLength, s.contentLength))
            }
        case .tableDelimiter:
            storage.addAttribute(.foregroundColor, value: theme.color(.marks), range: range(s.quoteLength, s.contentLength))
            inline = false
        case .bullet, .ordered, .task:
            // Widen the indent so that nested lists are easy to see. Tabs are already wide.
            let gap = Self.indentUnit - width(" ", font(size))
            for i in s.quoteLength..<s.markerStart where u[line.start + i] == 32 {
                storage.addAttribute(.kern, value: gap, range: range(i, i + 1))
            }
            let m = s.markerStart
            storage.addAttribute(.foregroundColor, value: theme.color(hasMarker ? .marks : .secondary), range: range(m, s.bodyStart))
            if !hasMarker, s.kind == .bullet {
                storage.addAttribute(.mdSubstitute, value: "•", range: range(m, m + 1))
            }
            if !hasMarker, case .task(let state) = s.kind {
                let mark = s.bodyStart - 3
                // A numbered task keeps its number.
                syntax(s.markerLength > 6 ? mark - 1 : m, mark, shows: false)
                storage.addAttributes([.mdSubstitute: Self.box(state), .mdCheckbox: true, .font: boxFont,
                                       .baselineOffset: -1.5,
                                       .foregroundColor: theme.color(state.isClosed ? .secondary : .accent)],
                                      range: range(mark, mark + 1))
                syntax(mark + 1, mark + 2, shows: false)
            }
        default:
            break
        }

        guard inline, s.bodyStart < s.contentLength else { return }
        let (styles, links, marks) = InlineParser.parse(Array(u[(line.start + s.bodyStart)..<(line.start + s.contentLength)]))
        let done = if case .task(let state) = s.kind { state.isClosed } else { false }
        let base = TextBase(size: size, isMono: mono, isBold: bold, isDone: done)
        var i = 0
        while i < styles.count {
            var j = i + 1
            while j < styles.count, styles[j] == styles[i] { j += 1 }
            let r = styles[i]
            let lo = s.bodyStart + i, hi = s.bodyStart + j
            if !r.isEmpty || done {
                storage.addAttributes(attributes(r, base), range: range(lo, hi))
            }
            i = j
        }
        func inLine(_ part: Range<Int>) -> Range<Int> { (part.lowerBound + s.bodyStart)..<(part.upperBound + s.bodyStart) }
        for mark in marks {
            let part = inLine(mark.range)
            syntax(part.lowerBound, part.upperBound, shows: shown.contains(inLine(mark.of)))
        }
        for link in links where !link.isEmbed {
            let isShown = shown.contains(inLine(link.range))
            let r = range(s.bodyStart + link.range.lowerBound, s.bodyStart + link.range.upperBound)
            storage.addAttribute(.mdLink, value: LinkMark(link.note, needsCommand: isShown), range: r)
            #if os(macOS)
            if !isShown { storage.addAttribute(.cursor, value: NSCursor.pointingHand, range: r) }
            #endif
            guard !linkExists(link.name) else { continue }
            // Only the label: the brackets keep their own colour.
            for i in link.range where !styles[i].contains(.syntax) {
                storage.addAttributes(missing, range: range(s.bodyStart + i, s.bodyStart + i + 1))
            }
        }
    }
}
