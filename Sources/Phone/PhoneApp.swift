import UIKit

@main
final class PhoneApp: UIResponder, UIApplicationDelegate {
    /// Keyboards from other apps can send what is typed to their makers, so only the phone's own are allowed.
    func application(_ app: UIApplication, shouldAllowExtensionPointIdentifier point: UIApplication.ExtensionPointIdentifier) -> Bool { point != .keyboard }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        Appearance.isSystemDark = scene.traitCollection.userInterfaceStyle == .dark
        let window = UIWindow(windowScene: scene)
        self.window = window
        Appearance.onUse = { [weak window] mode in
            window?.overrideUserInterfaceStyle = switch mode { case .system: .unspecified; case .light: .light; case .dark: .dark }
        }
        ThemeStore.shared.applyMode()
        window.rootViewController = Home()
        window.makeKeyAndVisible()
        NotificationCenter.default.addObserver(forName: UIContentSizeCategory.didChangeNotification, object: nil, queue: .main) { _ in ThemeStore.shared.sizeChanged() }
        #if TESTS
        runTests(window)
        #endif
    }

    /// Fonts and tabs belong to a theme, so they change with the mode. Colours do so by themselves.
    func windowScene(_ scene: UIWindowScene, didUpdate old: UICoordinateSpace, interfaceOrientation: UIInterfaceOrientation, traitCollection: UITraitCollection) {
        let isDark = scene.traitCollection.userInterfaceStyle == .dark
        guard isDark != Appearance.isSystemDark else { return }
        Appearance.isSystemDark = isDark
        ThemeStore.shared.modeChanged()
    }

    private var home: Home? { window?.rootViewController as? Home }
    func sceneWillResignActive(_ scene: UIScene) { home?.leaving() }
    func sceneDidEnterBackground(_ scene: UIScene) { home?.leaving() }
    func sceneWillEnterForeground(_ scene: UIScene) { home?.returned() }
}
