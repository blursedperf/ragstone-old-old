import AppKit

/// The mouse in the box of properties.
extension PropertiesView: PointerView {
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if layout.yaml.contains(point) {
            finish(saving: true)
            properties?.editAsYAML()
            return
        }
        // A click elsewhere in the box saves what was being typed. It can move things, so look first.
        guard let (place, act) = target(at: point) else { return finish(saving: true) }
        let name = row(place).flatMap { entries.indices.contains($0) ? entries[$0].property.name : nil }
        if editing != nil, editing != place { finish(saving: true) }
        guard name == nil || row(place).map({ entries.indices.contains($0) && entries[$0].property.name == name }) == true else { return }
        focus = place
        act()
    }

    /// What is at a point, and what a click on it does.
    private func target(at point: NSPoint) -> (Focus, () -> Void)? {
        if layout.headerFrame.contains(point) {
            return (.header, { [self] in
                move(to: .header)
                press()
            })
        }
        if layout.add.contains(point) { return (.add, { [self] in addRow() }) }
        guard let n = layout.rows.firstIndex(where: { $0.frame.contains(point) }) else { return nil }
        let row = layout.rows[n]
        if let kind = row.kinds.first(where: { $0.frame.contains(point) })?.kind {
            return (.kind, { [self] in
                draft?.choosing = kind
                choose()
            })
        }
        guard n < entries.count else { return (.name(n), { [self] in if draft?.choosing == nil { edit(.name(n)) } else { backToName() } }) }
        if row.icon.contains(point) { return (.type(n), { [self] in showKinds(n) }) }
        if point.x < layout.divider { return (.name(n), { [self] in edit(.name(n)) }) }
        if let gone = row.chips.firstIndex(where: { $0.cross.insetBy(dx: -2, dy: -2).contains(point) }), entries[n].isSimple {
            return (.value(n), { [self] in
                var items = PropertiesLayout.items(entries[n].property.value)
                items.remove(at: gone)
                setItems(n, items)
                if editing == nil { move(to: .value(n)) }
            })
        }
        return (.value(n), { [self] in if editing != .value(n) { edit(.value(n)) } })
    }

    func pointer(at point: NSPoint, command: Bool) -> NSCursor? {
        guard let n = layout.rows.firstIndex(where: { $0.frame.contains(point) }) else { return .pointingHand }
        let row = layout.rows[n], isName = point.x < layout.divider
        if row.icon.contains(point) || row.chips.contains(where: { $0.cross.contains(point) }) || row.kinds.contains(where: { $0.frame.contains(point) }) { return .pointingHand }
        if !isName, n < entries.count { return kinds[n] == .checkbox ? .pointingHand : entries[n].isSimple ? .iBeam : .arrow }
        return isName ? .iBeam : .arrow
    }

    // MARK: The menu of a property

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        return layout.rows.firstIndex { $0.frame.contains(point) }.flatMap { entries.indices.contains($0) ? menu(for: $0) : nil }
    }

    func showKinds(_ n: Int) {
        finish(saving: true)
        move(to: .type(n))
        menu(for: n).popUp(positioning: nil, at: NSPoint(x: layout.rows[n].icon.minX, y: layout.rows[n].icon.maxY + 2), in: self)
    }

    private func menu(for n: Int) -> NSMenu {
        let menu = NSMenu()
        menu.allowsContextMenuPlugIns = false
        for (k, kind) in PropertyKind.allCases.enumerated() {
            let item = menu.addItem(withTitle: kind.name, action: #selector(kindChosen(_:)), keyEquivalent: "")
            item.image = NSImage(systemSymbolName: kind.symbol, accessibilityDescription: nil)
            (item.target, item.tag, item.state) = (self, n * 10 + k, kind == kinds[n] ? .on : .off)
        }
        menu.addItem(.separator())
        let gone = menu.addItem(withTitle: "Remove Property", action: #selector(removeChosen(_:)), keyEquivalent: "")
        (gone.target, gone.tag) = (self, n)
        return menu
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(kindChosen(_:)) || entries.indices.contains(item.tag / 10) && entries[item.tag / 10].isSimple
    }

    @objc private func kindChosen(_ item: NSMenuItem) {
        let n = item.tag / 10
        if entries.indices.contains(n), PropertyKind.allCases[item.tag % 10] != kinds[n] { setKind(PropertyKind.allCases[item.tag % 10], n) }
    }

    @objc private func removeChosen(_ item: NSMenuItem) {
        focus = .type(item.tag)
        remove(item.tag)
    }
}
