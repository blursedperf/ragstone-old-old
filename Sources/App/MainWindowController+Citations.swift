import AppKit

/// The AGLC4 commands, and the count of problems at the foot of the window.
extension MainWindowController {
    private var cites: CiteCoordinator { editor.cites }

    func setUpCitations() {
        layout.bottom.cites.target = self
        layout.bottom.cites.action = #selector(listCitations(_:))
        NotificationCenter.default.addObserver(self, selector: #selector(citationsChanged), name: CiteCoordinator.changed, object: nil)
    }

    @objc private func citationsChanged(_ notification: Notification) { if notification.object as? NSTextView === editor.textView { showCitationCount() } }

    func showCitationCount() {
        let button = layout.bottom.cites
        button.isHidden = editor.note == nil || !cites.isOn
        guard let note = cites.note else { return }
        let errors = note.issues.filter { $0.severity == .error }.count, warnings = note.issues.filter { $0.severity == .warning }.count
        let counts = [(errors, "error"), (warnings, "warning")].filter { $0.0 > 0 }.map { DrawbridgeSearch.count($0.0, $0.1) }
        button.title = "AGLC4: " + (counts.isEmpty ? "no problems" : counts.joined(separator: ", "))
        button.image = NSImage(systemSymbolName: errors > 0 ? "xmark.circle" : warnings > 0 ? "exclamationmark.triangle" : "checkmark", accessibilityDescription: nil)
        layout.bottom.themeChanged()
    }

    // MARK: Commands

    /// Each problem in the note, to go to. From the keyboard it opens at the caret.
    @objc func listCitations(_ sender: Any?) {
        guard let note = cites.note else { return }
        let menu = NSMenu(), text = editor.textView.string
        for issue in note.issues.prefix(200) {
            let number = note.footnotes.all.first { $0.holds(issue.range.lowerBound, issue.range.upperBound) }?.number
            let words = text.cut(issue.range).trimmed.replacingOccurrences(of: "\n", with: " ")
            let item = menu.addItem(withTitle: "\(number.map { "\($0)  " } ?? "")\(words.count > 32 ? words.prefix(32) + "…" : words):  \(issue.message.count > 70 ? issue.message.prefix(70) + "…" : issue.message)", action: #selector(goToCitation(_:)), keyEquivalent: "")
            item.image = NSImage(systemSymbolName: issue.severity == .error ? "xmark.circle" : issue.severity == .warning ? "exclamationmark.triangle" : "info.circle", accessibilityDescription: issue.severity.title)
            (item.target, item.representedObject) = (self, issue)
        }
        if note.issues.isEmpty { menu.addItem(withTitle: "No problems", action: nil, keyEquivalent: "") }
        if note.issues.contains(where: { $0.fix != nil }) {
            menu.addItem(.separator())
            menu.addItem(withTitle: "Fix All That Can Be Fixed", action: #selector(fixCitations(_:)), keyEquivalent: "").target = self
        }
        OpenMenu.show(menu, under: layout.bottom.cites)
    }

    @objc private func goToCitation(_ item: NSMenuItem) { (item.representedObject as? CiteIssue).map(cites.show) }

    @objc func fixCitations(_ sender: Any?) {
        let count = cites.fixAll()
        Dialog.tell(count == 0 ? "Nothing here can be fixed for you" : "Fixed \(DrawbridgeSearch.count(count, "problem"))", count == 0 ? "What is left needs a decision, such as which page is meant." : "Undo puts it all back.", over: window)
    }

    /// Ticks or unticks the note's "aglc" property.
    @objc func toggleCitations(_ sender: Any?) {
        let isOn = cites.isOn
        do {
            guard let edit = try PropertyChange.edit(Array(editor.textView.string.utf16), CiteSettings.property, to: .checkbox(!isOn)) else { return }
            editor.apply([edit])
            if !isOn, CiteSettings.current.scope == .off { CiteSettings.current.scope = .marked }
        } catch { Dialog.tell(error.localizedDescription, over: window) }
    }

    func validateCitations(_ item: NSMenuItem) -> Bool? {
        switch item.action {
        case #selector(toggleCitations(_:)):
            item.state = cites.isOn ? .on : .off
            return editor.note != nil
        case #selector(listCitations(_:)), #selector(fixCitations(_:)): return editor.note != nil && cites.note != nil
        default: return nil
        }
    }
}

final class CitationsPage: SettingsPage {
    override func addRows() {
        let settings = CiteSettings.current, scopes = CiteSettings.Scope.allCases
        add("Check citations in", popUp(scopes.map(\.title), scopes.firstIndex(of: settings.scope)) { CiteSettings.current.scope = scopes[$0] },
            about: "Footnotes are checked against the Australian Guide to Legal Citation, 4th edition. Insert › Check This Note Against AGLC4 ticks a note’s “aglc” property. Unticked, a note is left out.")
        add("Underline problems", toggle(settings.underlines) { CiteSettings.current.underlines = $0 }, about: "Rest the pointer on an underline to see the rule and put it right.")
        add("Show suggestions", toggle(settings.showsInfo) { CiteSettings.current.showsInfo = $0 }, about: "Lesser points, dotted, such as what may be the start of a citation.")
        add("Ignored rules", field(settings.off.sorted().joined(separator: ", "), "None") {
            CiteSettings.current.off = Set($0.split(whereSeparator: { ", \n".contains($0) }).map(String.init))
            return true
        }, about: "By name, with commas between them. Ignore This Rule beside a problem adds to it.")
    }
}
