import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    static let secureInputKey = "secureKeyboardEntry"
    private var main: MainWindowController!
    private var secureInputOn = false
    private var menu: MainMenu!
    private lazy var settings = SettingsWindowController()
    private lazy var shortcuts = ShortcutsWindowController(.shared)

    func applicationWillFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [
            Self.secureInputKey: true,
            "NSDisabledDictationMenuItem": true,
            "NSQuitAlwaysKeepsWindows": false,
        ])
        NSWindow.allowsAutomaticWindowTabbing = false
        menu = MainMenu(.shared)
        NSApp.mainMenu = menu.bar
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        ThemeStore.shared.applyMode()
        main = MainWindowController()
        main.showWindow(nil)
        main.reopenLastFolder()
        NSApp.activate()
    }

    func applicationDidBecomeActive(_ notification: Notification) { updateSecureInput() }

    func applicationDidResignActive(_ notification: Notification) {
        updateSecureInput()
        _ = main?.panes.saveAll()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if main.panes.saveAll() || SaveAlerts.discard(main.content.file, title: "Quit without saving?", button: "Quit Without Saving") {
            return .terminateNow
        }
        return .terminateCancel
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    @objc func showSettings(_ sender: Any?) { settings.show(main) }
    @objc func chooseFolder(_ sender: Any?) {
        main.showWindow(nil)
        main.chooseFolder(sender)
    }

    @objc func showShortcuts(_ sender: Any?) { shortcuts.showWindow(sender) }

    // MARK: Secure keyboard entry

    /// While Ragstone is in front, stops other processes from watching the keyboard.
    /// The system counts calls, so each enable needs exactly one disable.
    private func updateSecureInput() {
        let wanted = NSApp.isActive && UserDefaults.standard.bool(forKey: Self.secureInputKey)
        guard wanted != secureInputOn else { return }
        secureInputOn = wanted
        _ = wanted ? EnableSecureEventInput() : DisableSecureEventInput()
    }

    @objc func toggleSecureInput(_ sender: Any?) {
        UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: Self.secureInputKey), forKey: Self.secureInputKey)
        updateSecureInput()
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleSecureInput(_:)) {
            item.state = UserDefaults.standard.bool(forKey: Self.secureInputKey) ? .on : .off
        }
        return true
    }
}
