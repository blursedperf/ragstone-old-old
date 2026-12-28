import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private static let secureInputKey = "secureKeyboardEntry"
    private var main: MainWindowController!
    private var secureInputOn = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [
            Self.secureInputKey: true,
            "NSDisabledDictationMenuItem": true,
            "NSQuitAlwaysKeepsWindows": false,
        ])
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.mainMenu = makeMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        main = MainWindowController()
        main.showWindow(nil)
        main.reopenLastFolder()
        NSApp.activate()
    }

    func applicationDidBecomeActive(_ notification: Notification) { updateSecureInput() }

    func applicationDidResignActive(_ notification: Notification) {
        updateSecureInput()
        _ = main?.content.save()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if main.content.save() { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Quit without saving?"
        alert.informativeText = "Your latest changes to this file have not been saved."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Quit Without Saving").hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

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

    // MARK: Menus

    private func makeMenu() -> NSMenu {
        let bar = NSMenu()
        func menu(_ title: String, _ build: (NSMenu) -> Void) {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let sub = NSMenu(title: title)
            build(sub)
            item.submenu = sub
            bar.addItem(item)
        }
        func add(_ m: NSMenu, _ title: String, _ action: Selector, _ key: String = "",
                 _ flags: NSEvent.ModifierFlags = .command, tag: Int = 0) {
            let item = m.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = flags
            item.tag = tag
        }
        // No Services submenu: it exists to hand text to other apps.
        menu("Ragstone") { m in
            add(m, "About Ragstone", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
            m.addItem(.separator())
            add(m, "Secure Keyboard Entry", #selector(toggleSecureInput(_:)))
            m.addItem(.separator())
            add(m, "Hide Ragstone", #selector(NSApplication.hide(_:)), "h")
            add(m, "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
            m.addItem(.separator())
            add(m, "Quit Ragstone", #selector(NSApplication.terminate(_:)), "q")
        }
        menu("File") { m in
            add(m, "New Note", #selector(MainWindowController.newNote(_:)), "n")
            add(m, "New Folder", #selector(MainWindowController.newFolder(_:)), "n", [.command, .shift])
            m.addItem(.separator())
            add(m, "Choose Folder…", #selector(MainWindowController.chooseFolder(_:)), "o")
            m.addItem(.separator())
            add(m, "Save", #selector(MainWindowController.saveNote(_:)), "s")
        }
        menu("Edit") { m in
            add(m, "Undo", Selector(("undo:")), "z")
            add(m, "Redo", Selector(("redo:")), "z", [.command, .shift])
            m.addItem(.separator())
            add(m, "Cut", #selector(NSText.cut(_:)), "x")
            add(m, "Copy", #selector(NSText.copy(_:)), "c")
            add(m, "Paste", #selector(NSText.paste(_:)), "v")
            add(m, "Select All", #selector(NSText.selectAll(_:)), "a")
            m.addItem(.separator())
            let find = #selector(NSTextView.performFindPanelAction(_:))
            add(m, "Find…", find, "f", tag: Int(NSFindPanelAction.showFindPanel.rawValue))
            add(m, "Find Next", find, "g", tag: Int(NSFindPanelAction.next.rawValue))
            add(m, "Find Previous", find, "g", [.command, .shift], tag: Int(NSFindPanelAction.previous.rawValue))
            m.addItem(.separator())
            add(m, "Check Spelling While Typing", #selector(NSTextView.toggleContinuousSpellChecking(_:)))
        }
        menu("Insert") { m in
            add(m, "Embed File…", #selector(MainWindowController.embedFile(_:)), "e", [.command, .shift])
        }
        menu("Format") { m in
            add(m, "Bold", #selector(EditorTextView.toggleBold(_:)), "b")
            add(m, "Italic", #selector(EditorTextView.toggleItalic(_:)), "i")
        }
        menu("View") { m in
            add(m, "Toggle Sidebar", #selector(MainWindowController.toggleSidebar(_:)), "s", [.command, .control])
            add(m, "Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])
        }
        menu("Window") { m in
            add(m, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
            add(m, "Zoom", #selector(NSWindow.performZoom(_:)))
            add(m, "Close", #selector(NSWindow.performClose(_:)), "w")
            NSApp.windowsMenu = m
        }
        return bar
    }
}
