import AppKit

/// Light and dark mode on the Mac.
enum Appearance {
    static let textScale: CGFloat = 1
    static var isDark: Bool { NSApplication.shared.effectiveAppearance.isDark }

    static func watch(_ changed: @escaping () -> Void) -> Any? {
        NSApplication.shared.observe(\.effectiveAppearance) { _, _ in DispatchQueue.main.async { changed() } }
    }

    static func use(_ mode: ThemeStore.Mode) {
        NSApp.appearance = switch mode {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}

extension NSColor {
    /// Follows light and dark mode by itself.
    static func adaptive(_ pick: @escaping (_ isDark: Bool) -> NSColor) -> NSColor { NSColor(name: nil) { pick($0.isDark) } }
}

extension NSFont {
    static func made(from descriptor: NSFontDescriptor, _ size: CGFloat) -> NSFont? { NSFont(descriptor: descriptor, size: size) }

    static func named(_ family: String, isBold: Bool, _ size: CGFloat) -> NSFont? {
        NSFontManager.shared.font(withFamily: family, traits: isBold ? .boldFontMask : [], weight: isBold ? 9 : 5, size: size)
    }

    var slanted: NSFont { NSFont(descriptor: fontDescriptor.withSymbolicTraits(fontDescriptor.symbolicTraits.union(.italic)), size: pointSize) ?? self }
}
