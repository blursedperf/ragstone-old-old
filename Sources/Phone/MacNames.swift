import UIKit

// The code both apps share is written with the Mac's names. These are what they stand for here.

typealias NSColor = UIColor
typealias NSFont = UIFont
typealias NSFontDescriptor = UIFontDescriptor
typealias NSBezierPath = UIBezierPath
typealias NSRect = CGRect
typealias NSPoint = CGPoint
typealias NSSize = CGSize

extension UIColor {
    static var textBackgroundColor: UIColor { .systemBackground }
    static var windowBackgroundColor: UIColor { .secondarySystemBackground }
    static var textColor: UIColor { .label }
    static var secondaryLabelColor: UIColor { .secondaryLabel }
    static var tertiaryLabelColor: UIColor { .tertiaryLabel }
    static var linkColor: UIColor { .link }
    static var controlAccentColor: UIColor { .systemBlue }
    static var alternateSelectedControlTextColor: UIColor { .white }
    static var separatorColor: UIColor { .separator }
    static var selectedTextBackgroundColor: UIColor { .systemBlue.withAlphaComponent(0.25) }

    convenience init(srgbRed red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { self.init(red: red, green: green, blue: blue, alpha: alpha) }

    static func adaptive(_ pick: @escaping (_ isDark: Bool) -> UIColor) -> UIColor { UIColor { pick($0.userInterfaceStyle == .dark) } }

    enum Space { case sRGB }
    /// Its colour in the mode that is showing.
    func usingColorSpace(_ space: Space) -> UIColor? { resolvedColor(with: UITraitCollection(userInterfaceStyle: Appearance.isDark ? .dark : .light)) }

    func blended(withFraction part: CGFloat, of other: UIColor) -> UIColor? {
        func parts(_ color: UIColor) -> [CGFloat] {
            var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            return [r, g, b, a]
        }
        let mix = zip(parts(self), parts(other)).map { $0 * (1 - part) + $1 * part }
        return UIColor(red: mix[0], green: mix[1], blue: mix[2], alpha: mix[3])
    }
}

extension UIFont {
    static func made(from descriptor: UIFontDescriptor, _ size: CGFloat) -> UIFont? { UIFont(descriptor: descriptor, size: size) }

    static func named(_ family: String, isBold: Bool, _ size: CGFloat) -> UIFont? {
        guard UIFont.familyNames.contains(family) else { return nil }
        let plain = UIFontDescriptor(fontAttributes: [.family: family])
        return UIFont(descriptor: isBold ? plain.withSymbolicTraits(.traitBold) ?? plain : plain, size: size)
    }

    var slanted: UIFont {
        fontDescriptor.withSymbolicTraits(fontDescriptor.symbolicTraits.union(.traitItalic)).map { UIFont(descriptor: $0, size: pointSize) } ?? self
    }
}

extension CGRect {
    func fill() { UIRectFill(self) }
}

/// Light and dark mode on the phone. The window says which is showing.
enum Appearance {
    static var isSystemDark = false
    static var onUse: (ThemeStore.Mode) -> Void = { _ in }
    /// A phone is held closer than a Mac, but its text is still larger. It also follows the size chosen in Settings.
    static var textScale: CGFloat { UIFontMetrics(forTextStyle: .body).scaledValue(for: 17) / 15 }

    static var isDark: Bool {
        switch ThemeStore.Mode(rawValue: UserDefaults.standard.string(forKey: "themeMode") ?? "") ?? .system {
        case .system: isSystemDark
        case .light: false
        case .dark: true
        }
    }

    /// The window calls the theme store itself.
    static func watch(_ changed: @escaping () -> Void) -> Any? { nil }
    static func use(_ mode: ThemeStore.Mode) { onUse(mode) }
}
