#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Hides Markdown punctuation while glyphs are being made, so the text itself is
/// never changed, and draws code backgrounds, quote bars and rules.
final class MarkdownLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    override init() {
        super.init()
        delegate = self
        allowsNonContiguousLayout = true
    }

    required init?(coder: NSCoder) { nil }

    func layoutManager(_ lm: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
                       properties: UnsafePointer<NSLayoutManager.GlyphProperty>,
                       characterIndexes: UnsafePointer<Int>, font: NSFont, forGlyphRange range: NSRange) -> Int {
        guard let storage = textStorage, range.length > 0 else { return 0 }
        var newGlyphs: [CGGlyph] = []
        var newProperties: [NSLayoutManager.GlyphProperty] = []
        var run = NSRange(location: 0, length: 0)
        var hidden = false, collapsed = false
        var substitute: CGGlyph?

        for i in 0..<range.length {
            let c = characterIndexes[i]
            guard c < storage.length else { return 0 }
            if !NSLocationInRange(c, run) {
                let a = storage.attributes(at: c, effectiveRange: &run)
                hidden = a[.mdHidden] != nil
                collapsed = a[.mdCollapsed] != nil
                substitute = (a[.mdSubstitute] as? String).flatMap { Self.glyph($0, font) }
                if hidden || collapsed || substitute != nil, newGlyphs.isEmpty {
                    newGlyphs = Array(UnsafeBufferPointer(start: glyphs, count: range.length))
                    newProperties = Array(UnsafeBufferPointer(start: properties, count: range.length))
                }
            }
            if hidden {
                newProperties[i] = .null
            } else if collapsed {
                newProperties[i] = .controlCharacter
            } else if let substitute {
                newGlyphs[i] = substitute
                newProperties[i] = []
            }
        }
        guard !newGlyphs.isEmpty else { return 0 }
        lm.setGlyphs(newGlyphs, properties: newProperties, characterIndexes: characterIndexes, font: font, forGlyphRange: range)
        return range.length
    }

    private static func glyph(_ s: String, _ font: NSFont) -> CGGlyph? {
        var unit = Array(s.utf16)
        var glyph: CGGlyph = 0
        return CTFontGetGlyphsForCharacters(font, &unit, &glyph, 1) ? glyph : nil
    }

    func layoutManager(_ lm: NSLayoutManager, shouldUse action: NSLayoutManager.ControlCharacterAction,
                       forControlCharacterAt index: Int) -> NSLayoutManager.ControlCharacterAction {
        textStorage?.attribute(.mdCollapsed, at: index, effectiveRange: nil) != nil ? .zeroAdvancement : action
    }

    override func drawBackground(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
        if let storage = textStorage, let container = textContainers.first {
            enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, fragment, _ in
                let c = self.characterIndexForGlyph(at: fragment.location)
                guard c < storage.length,
                      let d = storage.attribute(.mdDecoration, at: c, effectiveRange: nil) as? Decoration else { return }
                let left = CGFloat(d.quoteDepth) * Styler.quoteStep
                let box = NSRect(x: origin.x + rect.minX, y: origin.y + rect.minY, width: container.size.width, height: rect.height)
                if let callout = d.callout {
                    callout.color.withAlphaComponent(0.1).setFill()
                    NSBezierPath(rect: box).fill()
                }
                if d.code {
                    Theme.current.color(.codeBackground).setFill()
                    NSRect(x: box.minX + left, y: box.minY, width: box.width - left, height: box.height).fill()
                }
                if d.rule {
                    Theme.current.color(.line).setFill()
                    NSRect(x: box.minX + left, y: box.midY.rounded(), width: box.width - left, height: 1).fill()
                }
                for level in 0..<d.quoteDepth {
                    (d.callout.flatMap { level == 0 ? $0.color : nil } ?? Theme.current.color(.marks)).setFill()
                    NSRect(x: box.minX + CGFloat(level) * Styler.quoteStep + 3, y: box.minY, width: 3, height: box.height).fill()
                }
            }
        }
        super.drawBackground(forGlyphRange: glyphs, at: origin)
    }
}

extension Callout {
    /// The system's own colours, which suit light and dark.
    var color: NSColor {
        switch self {
        case .note: .systemBlue
        case .tip: .systemGreen
        case .question: .systemTeal
        case .warning: .systemOrange
        case .danger: .systemRed
        case .example: .systemPurple
        case .quote: .systemGray
        }
    }
}
