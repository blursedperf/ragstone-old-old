#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension Theme {
    // MARK: Fonts

    /// "system", "serif", "rounded", "mono", or the name of a font family on this Mac.
    /// A font that is not installed falls back to the system's.
    func font(_ size: CGFloat, mono: Bool, bold: Bool, italic: Bool) -> NSFont {
        let family = mono ? monoFont : bodyFont
        let weight: NSFont.Weight = bold ? .bold : .regular
        let system = NSFont.systemFont(ofSize: size, weight: weight)
        let designs: [String: NSFontDescriptor.SystemDesign] = ["serif": .serif, "rounded": .rounded]
        var font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : system
        if family == "mono" {
            font = .monospacedSystemFont(ofSize: size, weight: weight)
        } else if let design = designs[family], let descriptor = system.fontDescriptor.withDesign(design) {
            font = NSFont.made(from: descriptor, size) ?? font
        } else if family != "system", let named = NSFont.named(family, isBold: bold, size) {
            font = named
        }
        return italic ? font.slanted : font
    }
}

extension NSColor {
    /// #RRGGBB, or #RRGGBBAA to let what is behind show through.
    convenience init?(hex: String) {
        let digits = hex.dropFirst()
        guard hex.hasPrefix("#"), digits.count == 6 || digits.count == 8, digits.allSatisfy(\.isHexDigit),
              let value = UInt64(digits, radix: 16) else { return nil }
        let v = digits.count == 6 ? value << 8 | 0xFF : value
        func part(_ shift: UInt64) -> CGFloat { CGFloat(v >> shift & 0xFF) / 255 }
        self.init(srgbRed: part(24), green: part(16), blue: part(8), alpha: part(0))
    }
}
