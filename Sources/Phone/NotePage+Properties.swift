import UIKit

/// What the box of properties does when it is tapped.
extension NotePage {
    var properties: NoteProperties { painter.properties }

    func setUpProperties() {
        let box = properties.box
        box.onValue = { [weak self] in self?.changeValue($0) }
        box.onAdd = { [weak self] in self?.addProperty() }
        box.onText = { [weak self] in self?.properties.showAsText() }
        box.onResize = { [weak self] in self?.properties.resize() }
        box.menu = { [weak self] in self?.propertyMenu($0) ?? [] }
        text.onLayout = { [weak self] in self?.properties.laidOut() }
        readKinds()
    }

    /// What other notes use, which the index may have only just read.
    func readKinds() { properties.kinds = PropertyKinds(finder) }

    private func entry(_ n: Int) -> PropertyBlock.Entry? { properties.block.flatMap { $0.entries.indices.contains(n) ? $0.entries[n] : nil } }

    func changeValue(_ n: Int) {
        guard let entry = entry(n) else { return }
        guard entry.isSimple else {
            return confirm("“\(entry.property.name)” can only be changed as text", "Its value is written in a way that has no field of its own.", "Edit as Text") { [weak self] in self?.properties.showAsText() }
        }
        readKinds()
        let kind = properties.kinds.kind(of: entry.property)
        if kind == .checkbox {
            let isOn = if case .checkbox(true) = entry.property.value { true } else { false }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            properties.set(entry.property.name, to: .checkbox(!isOn))
        } else {
            view.endEditing(true)
            PropertySheet.present(properties, .value(entry.property.name, kind), over: self)
        }
    }

    func addProperty() {
        if let block = properties.block, !block.isPlain { return tell("These properties can only be changed as text", "They are written in a way that Ragstone does not have fields for.") }
        view.endEditing(true)
        readKinds()
        PropertySheet.present(properties, .name, over: self) { [weak self] in self?.add($0) }
    }

    /// With the kind other notes give it, or else the one its name suggests, which its menu can change.
    func add(_ name: String) {
        let kind = properties.kinds.usual(name) ?? PropertyKind.guess(name)
        properties.set(name, to: kind.start)
        properties.box.unfold()
        text.setContentOffset(.zero, animated: false)
        if kind != .checkbox { PropertySheet.present(properties, .value(name, kind), over: self) }
    }

    private func propertyMenu(_ n: Int) -> [UIMenuElement] {
        guard let entry = entry(n) else { return [] }
        readKinds()
        let name = entry.property.name, value = entry.property.value, now = properties.kinds.kind(of: entry.property)
        let open = PropertiesBox.link(value).map { link in UIAction(title: "Open “\(link)”", image: UIImage(systemName: "arrow.up.right")) { [weak self] _ in self?.onFollow(NoteLink(link)) } }
        let kinds = PropertyKind.allCases.map { kind in
            UIAction(title: kind.name, image: UIImage(systemName: kind.symbol), attributes: entry.isSimple ? [] : .disabled, state: kind == now ? .on : .off) { [weak self] _ in self?.setKind(kind, entry.property) }
        }
        return [
            UIMenu(options: .displayInline, children: open.map { [$0] } ?? []),
            UIMenu(title: "Kind", options: .displayInline, children: kinds),
            UIMenu(options: .displayInline, children: [
                UIAction(title: "Rename…", image: UIImage(systemName: "pencil")) { [weak self] _ in
                    self?.ask("Rename “\(name)”", "Rename", name) { self?.rename(name, to: $0.trimmingCharacters(in: .whitespaces)) }
                },
                UIAction(title: "Remove", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
                    if let self, let block = self.properties.block { self.properties.write(block.removing(name)) }
                },
            ]),
        ]
    }

    func setKind(_ kind: PropertyKind, _ property: Property) {
        PropertyKinds.choose(kind, for: property.name, in: properties.kinds.folder)
        if property.value != .empty || kind.start != .empty { properties.set(property.name, to: kind.converted(property.value)) }
        properties.resize()
    }

    func rename(_ name: String, to new: String) {
        guard !new.isEmpty, new != name else { return }
        if let block = properties.block?.renaming(name, to: new) { properties.write(block) } else { tell("This note already has “\(new)”") }
    }
}
