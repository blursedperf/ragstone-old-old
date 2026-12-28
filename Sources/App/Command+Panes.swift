import AppKit

extension CommandList {
    /// The names, order and shortcuts are Reedlight's.
    static let panes = Menu(title: "Panes", groups: [
        sides("app:split-", "Split", #selector(MainWindowController.splitPane(_:)), order: [.right, .down, .left, .up], keys: [.right: Shortcut("\\"), .down: Shortcut("\\", [.shift, .command])], aliases: ["Side by side", "New pane"]),
        sides("app:focus-pane-", "Go to Pane", #selector(MainWindowController.goToPane(_:)), arrows: [.option, .command], isPlace: true)
            + [Command("app:next-pane", "Next Pane", #selector(MainWindowController.stepPane(_:)), tag: 1, aliases: ["Cycle panes"]),
               Command("app:previous-pane", "Previous Pane", #selector(MainWindowController.stepPane(_:)), tag: -1)],
        sides("app:move-tab-", "Move Tab", #selector(MainWindowController.moveTabToPane(_:)), arrows: [.option, .shift, .command]),
        zip(["Narrow", "Widen", "Shorten", "Heighten"], zip(["narrower", "wider", "shorter", "taller"], zip(PaneTree.Side.allCases, arrows))).map { title, rest in
            Command("app:pane-" + rest.0, title + " Pane", #selector(MainWindowController.resizePane(_:)), Shortcut(rest.1.1, [.control, .command]), tag: rest.1.0.rawValue, aliases: ["Resize pane"])
        } + [Command("app:equalise-panes", "Equalise Panes", #selector(MainWindowController.equalisePanes(_:)), Shortcut("=", [.shift, .command]), aliases: ["Equalize panes", "Same size"])],
        [Command("app:toggle-stacked-tabs", "Looseleaf Tabs", #selector(MainWindowController.toggleLooseleaf(_:)), aliases: ["Stacked tabs", "Sliding panes", "Side by side"])],
        [Command("app:zoom-pane", "Zoom Pane", #selector(MainWindowController.zoomPane(_:)), Shortcut("return", [.shift, .command]), aliases: ["Maximise pane", "Full screen pane"]),
         Command("app:rotate-split", "Rotate Split", #selector(MainWindowController.rotatePanes(_:)), aliases: ["Rotate panes", "Flip split"])],
        sides("app:swap-pane-", "Swap Pane", #selector(MainWindowController.swapPane(_:)), isPlace: true, aliases: ["Exchange panes"]),
        [Command("app:close-pane", "Close Pane", #selector(MainWindowController.closePane(_:)), aliases: ["Close all tabs in this pane"]),
         Command("app:close-other-panes", "Close Other Panes", #selector(MainWindowController.closeOtherPanes(_:)), aliases: ["Only this pane"]),
         Command("app:merge-panes", "Merge All Panes", #selector(MainWindowController.mergePanes(_:)), aliases: ["Unsplit"])],
    ])

    private static let arrows = ["left", "right", "up", "down"]

    /// A command for each side. Those about a place say "above" rather than "up".
    private static func sides(_ id: String, _ title: String, _ action: Selector, order: [PaneTree.Side] = PaneTree.Side.allCases, keys: [PaneTree.Side: Shortcut] = [:],
                              arrows held: Shortcut.Modifiers? = nil, isPlace: Bool = false, aliases: [String] = []) -> [Command] {
        order.map { side in
            let name = arrows[side.rawValue], word = isPlace ? ["Left", "Right", "Above", "Below"][side.rawValue] : name.capitalized
            return Command(id + name, title + " " + word, action, keys[side] ?? held.map { Shortcut(name, $0) }, tag: side.rawValue, aliases: aliases)
        }
    }
}
