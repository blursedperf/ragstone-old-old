import AppKit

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

        func change(_ part: WritableKeyPath<FootnoteSettings, Bool>) -> Switch { toggle(FootnoteSettings.current[keyPath: part]) { FootnoteSettings.current[keyPath: part] = $0 } }
        add("Write footnotes in", popUp(["A strip below the note", "The note itself"], FootnoteSettings.current.usesStrip ? 0 : 1) { FootnoteSettings.current.usesStrip = $0 == 0 }, about: "The strip shows the same note at its footnotes, so the sentence you are writing stays in sight.")
        add("Go back when a footnote is done", change(\.goesBack), about: "Return after its last full stop, or Escape anywhere in it, goes back to its number in the text.")
        add("Close the strip as well", change(\.closesStrip), about: "Escape in a footnote with something written in it leaves the strip open.")
        add("Number footnotes in order", change(\.renumbers), about: "When a number is moved, added or taken out, the rest are numbered again. Only in notes that are checked.")
        add("Keep “(n 3)” on its footnote", change(\.follows), about: "The number changes when the footnote it was written about moves.")
        add("Move footnotes to the bottom", change(\.tidiesOnLeaving), about: "When you go to another note. Nothing else in the note is changed.")
        add("Turn ^[inline] footnotes into numbered ones", change(\.convertsInline), about: "When footnotes are added or tidied.")
        add("Count the words in footnotes", change(\.isCounted), about: "At the foot of the window. Turn it off for word limits that leave them out.")
    }
}
