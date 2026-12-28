import AppKit

enum SaveAlerts {
    /// First button: keep mine. Second: use what is on disk. Third: decide later.
    static func conflict(_ url: URL, missing: Bool) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = missing ? "“\(url.lastPathComponent)” was moved or deleted" : "“\(url.lastPathComponent)” was changed by another app"
        alert.informativeText = missing ? "You have unsaved changes to it." : "You also have unsaved changes. Which version do you want to keep?"
        alert.addButton(withTitle: missing ? "Save It Again" : "Keep Mine")
        alert.addButton(withTitle: missing ? "Discard Changes" : "Use Version on Disk").hasDestructiveAction = true
        alert.addButton(withTitle: "Decide Later")
        return alert.runModal()
    }

    static func failed(_ url: URL, _ error: Error) {
        let alert = NSAlert(error: error)
        alert.messageText = "“\(url.lastPathComponent)” could not be saved"
        alert.informativeText = error.localizedDescription + "\n\nYour changes are still open. Press ⌘S to try again."
        alert.runModal()
    }

    /// Asked when a save has failed or been put off. Returns whether to go ahead and lose the changes.
    static func discard(_ file: URL?, title: String, button: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = "Your latest changes to “\(file?.lastPathComponent ?? "this file")” have not been saved."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: button).hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }
}
