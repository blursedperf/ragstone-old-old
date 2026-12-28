import AppKit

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
            font = NSFont(descriptor: descriptor, size: size) ?? font
        } else if family != "system",
                  let named = NSFontManager.shared.font(withFamily: family, traits: bold ? .boldFontMask : [], weight: bold ? 9 : 5, size: size) {
            font = named
        }
        guard italic else { return font }
        let traits = font.fontDescriptor.symbolicTraits.union(.italic)
        return NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(traits), size: size) ?? font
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
