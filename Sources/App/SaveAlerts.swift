import AppKit

enum SaveAlerts {
    /// What to do with changes that clash with the file.
    enum Answer: Int { case keepMine, useDisk, later }

    static func conflict(_ url: URL, missing: Bool) -> Answer {
        let name = url.lastPathComponent
        let answer = Dialog(missing ? "“\(name)” was moved or deleted" : "“\(name)” was changed by another app",
                            missing ? "You have unsaved changes to it." : "You also have unsaved changes. Which version do you want to keep?",
                            buttons: [(missing ? "Save It Again" : "Keep Mine", .prominent), (missing ? "Discard Changes" : "Use Version on Disk", .warning), ("Decide Later", .plain)]).run()
        return Answer(rawValue: answer) ?? .later
    }

    static func failed(_ url: URL, _ error: Error) {
        Dialog.tell("“\(url.lastPathComponent)” could not be saved", error.localizedDescription + "\n\nYour changes are still open. Press ⌘S to try again.", over: nil)
    }

    /// Asked when a save has failed or been put off. Returns whether to go ahead and lose the changes.
    static func discard(_ file: URL?, title: String, button: String) -> Bool {
        Dialog(title, "Your latest changes to “\(file?.lastPathComponent ?? "this file")” have not been saved.", buttons: [(button, .warning), ("Cancel", .prominent)]).run() == 0
    }
}
