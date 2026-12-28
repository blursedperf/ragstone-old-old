import AppKit

/// The menu bar.
enum MainMenu {
    static func make() -> NSMenu {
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
            add(m, "Secure Keyboard Entry", #selector(AppDelegate.toggleSecureInput(_:)))
            m.addItem(.separator())
            add(m, "Hide Ragstone", #selector(NSApplication.hide(_:)), "h")
            add(m, "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
            m.addItem(.separator())
            add(m, "Quit Ragstone", #selector(NSApplication.terminate(_:)), "q")
        }
        menu("File") { m in
            add(m, "New Note", #selector(MainWindowController.newNote(_:)), "n")
            add(m, "New Folder", #selector(MainWindowController.newFolder(_:)), "n", [.command, .shift])
            add(m, "New Tab", #selector(MainWindowController.newTab(_:)), "t")
            m.addItem(.separator())
            add(m, "Choose Folder…", #selector(MainWindowController.chooseFolder(_:)), "o")
            m.addItem(.separator())
            add(m, "Save", #selector(MainWindowController.saveNote(_:)), "s")
            m.addItem(.separator())
            add(m, "Close Tab", #selector(MainWindowController.closeTab(_:)), "w")
            add(m, "Close Window", #selector(NSWindow.performClose(_:)), "w", [.command, .shift])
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
            m.addItem(withTitle: "Theme", action: nil, keyEquivalent: "").submenu = ThemeMenu.make()
            m.addItem(.separator())
            add(m, "Toggle Sidebar", #selector(MainWindowController.toggleSidebar(_:)), "s", [.command, .control])
            add(m, "Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])
        }
        menu("Window") { m in
            add(m, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
            add(m, "Zoom", #selector(NSWindow.performZoom(_:)))
            m.addItem(.separator())
            add(m, "Show Next Tab", #selector(MainWindowController.nextTab(_:)), "\t", .control)
            add(m, "Show Previous Tab", #selector(MainWindowController.previousTab(_:)), "\t", [.control, .shift])
            // Command-1 to Command-9 work without filling the menu.
            for n in 1...9 {
                add(m, "Tab \(n)", #selector(MainWindowController.selectTab(_:)), "\(n)", tag: n)
                m.items.last?.isHidden = true
                m.items.last?.allowsKeyEquivalentWhenHidden = true
            }
            NSApp.windowsMenu = m
        }
        return bar
    }
}
