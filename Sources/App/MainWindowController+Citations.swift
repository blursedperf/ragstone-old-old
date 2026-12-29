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

    // MARK: Footnotes

    /// The one with the keyboard: the note, or the strip below it.
    private var typing: EditorController {
        guard editor.hasStrip, let holder = window?.firstResponder as? NSView, holder.isDescendant(of: editor.strip) else { return editor }
        return editor.strip.editor
    }

    @objc func addFootnote(_ sender: Any?) { typing.addFootnote() }
    @objc func jumpFootnote(_ sender: Any?) { typing.jumpFootnote() }
    @objc func closeFootnotes(_ sender: Any?) { editor.strip.leave() }

    @objc func tidyFootnotes(_ sender: Any?) {
        switch editor.tidyFootnotes() {
        case true?: break
        case false?: Dialog.tell("The footnotes are tidy already", over: window)
        case nil: Dialog.tell("The footnotes were not moved", "Something in the note, such as a code block or a comment that is never closed, would have taken them in.", over: window)
        }
    }

    /// Another note is in use now. The last one's footnotes are put in order, once all this is done.
    func leaveNote() {
        guard editor.note != lastNote else { return }
        let old = lastNote
        lastNote = editor.note
        DispatchQueue.main.async { [weak self] in
            guard let self, let old, old != self.editor.note else { return }
            self.panes.allTabs.first { $0.editor.note == old }?.editor.tidyOnLeaving()
        }
    }

    func validateCitations(_ item: NSMenuItem) -> Bool? {
        switch item.action {
        case #selector(toggleCitations(_:)):
            item.state = cites.isOn ? .on : .off
            return editor.note != nil
        case #selector(listCitations(_:)), #selector(fixCitations(_:)): return editor.note != nil && cites.note != nil
        case #selector(addFootnote(_:)), #selector(jumpFootnote(_:)), #selector(tidyFootnotes(_:)): return editor.note != nil
        case #selector(closeFootnotes(_:)): return editor.hasStrip && editor.strip.isOpen
        default: return nil
        }
    }
}
