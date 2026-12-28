import AppKit

/// A plain-text view with every system feature that could pass text to another
/// process, device or service switched off.
class PrivateTextView: NSTextView {
    func harden() {
        isRichText = false
        importsGraphics = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isAutomaticTextCompletionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        smartInsertDeleteEnabled = false
        inlinePredictionType = .no
        writingToolsBehavior = .none
    }

    /// For editing text fields, in place of the window's own.
    static func forFields(_ editor: PrivateTextView = PrivateTextView()) -> PrivateTextView {
        editor.isFieldEditor = true
        editor.harden()
        editor.drawsBackground = false
        return editor
    }

    /// Offers nothing to the Services menu.
    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                                 returnType: NSPasteboard.PasteboardType?) -> Any? { nil }

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [.string] }

    override func copy(_ sender: Any?) {
        let range = selectedRange()
        guard range.length > 0 else { return }
        NSPasteboard.general.setPrivately((string as NSString).substring(with: range))
    }

    override func cut(_ sender: Any?) {
        guard selectedRange().length > 0 else { return }
        copy(sender)
        delete(sender)
    }

    /// Replaces the standard menu, which has Look Up, Translate, Search and Share.
    override func menu(for event: NSEvent) -> NSMenu? {
        window?.makeFirstResponder(self)
        let place = characterIndexForInsertion(at: convert(event.locationInWindow, from: nil))
        // The caret goes there, unless the click is on what is selected.
        if !NSLocationInRange(place, selectedRange()) { setSelectedRange(NSRange(location: place, length: 0)) }
        let menu = NSMenu()
        menu.allowsContextMenuPlugIns = false
        menu.addItem(withTitle: "Cut", action: #selector(cut(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Copy", action: #selector(copy(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Paste", action: #selector(paste(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Select All", action: #selector(selectAll(_:)), keyEquivalent: "")
        return menu
    }

    /// Force-click and three-finger tap look a word up, which can go online.
    override func quickLook(with event: NSEvent) {}
}

extension NSPasteboard {
    /// Copies for this Mac only, so Universal Clipboard does not send it to other devices.
    func setPrivately(_ text: String) {
        prepareForNewContents(with: .currentHostOnly)
        setString(text, forType: .string)
    }
}
