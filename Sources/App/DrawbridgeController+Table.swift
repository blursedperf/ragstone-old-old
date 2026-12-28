import AppKit

/// Fills the list.
extension DrawbridgeController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        switch rows[row] { case .header: DrawbridgeHeaderView.height; case .result(let result): result.isButton ? DrawbridgeButtonView.height : result.strip == nil ? DrawbridgeRowView.height(result) : DayStripView.height }
    }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] { case .header(let title): DrawbridgeHeaderView(title); case .result(let result): result.isButton ? DrawbridgeButtonView(result) : result.strip.map(DayStripView.init) ?? DrawbridgeRowView(result) }
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { DrawbridgeRowBackground() }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if case .header = rows[row] { false } else { true }
    }
}
