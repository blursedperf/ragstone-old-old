#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Which colours the Drawbridge has in each mode: the page's, or ones that set it apart.
enum DrawbridgeColors {
    /// A deep slate, for a dark Drawbridge over a light page whose theme has no dark one of its own. It is Reedlight's.
    static let slate: Palette = {
        let hex: [ThemeColor: String] = [
            .background: "#102026", .text: "#EEF7F8", .secondary: "#B7D0D6", .faint: "#87AAB4", .accent: "#2DD4BF", .fill: "#2DD4BF", .onFill: "#061B1E",
            .line: "#5E6B70", .hairline: "#3F4D52", .selection: "#1B4249", .chrome: "#1D2D33", .sidebar: "#13252C",
        ]
        return hex.compactMapValues(NSColor.init(hex:))
    }()

    static func light(_ light: Theme, isDark: Bool) -> Palette? { isDark ? light.drawbridgeLight ?? slate : light.light }

    /// A dark theme's own Drawbridge is always used, as it is made to go with it.
    static func dark(_ dark: Theme, isLight: Bool, _ light: Theme) -> Palette? { isLight ? light.light : dark.drawbridgeDark ?? dark.dark }
}
