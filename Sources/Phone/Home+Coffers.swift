import UIKit
import UniformTypeIdentifiers

/// Switching between Coffers, and making them.
extension Home: UIDocumentPickerDelegate {
    /// At launch: the Coffer that was open last.
    func openLast() {
        CofferPlaces.bringOld()
        guard let last = Coffers.all.first else {
            isOpening = true
            CofferPlaces.look { [weak self] in
                self?.isOpening = false
                self?.update()
            }
            return update()
        }
        // One in iCloud Drive can only be reached once the phone has said where that is.
        if case .inCloud = last.link {
            isOpening = true
            CofferPlaces.look { [weak self] in
                self?.isOpening = false
                self?.open(last)
            }
        } else {
            open(last)
            CofferPlaces.look {}
        }
        update()
    }

    func open(_ coffer: Coffer) {
        guard let (url, now) = CofferPlaces.open(coffer) else {
            update()
            return tell("“\(coffer.name)” could not be opened", "It was in \(FolderMap.folder(coffer.place)). It may have been moved or deleted, or iCloud Drive may be off.")
        }
        Coffers.opened(now)
        use(url, at: now.place)
    }

    func openCoffer(at place: String) { Coffers.all.first { $0.place == place }.map(open) }

    func forgetCoffer(at place: String) {
        Coffers.forget(place)
        usage.forget(folder: place)
        forgetTabs(of: place)
    }

    // MARK: Making and choosing

    /// The first one. Any that another device has put in iCloud Drive is used before a new one is made.
    func start(inCloud: Bool) {
        let start = (inCloud ? CofferPlaces.inCloud : CofferPlaces.onPhone) + "/"
        CofferPlaces.look { [weak self] in
            if let old = Coffers.all.first(where: { $0.place.hasPrefix(start) }) { self?.open(old) } else {
                self?.attempt { self?.open(try CofferPlaces.make("Notes", inCloud: inCloud, withWelcome: true)) }
            }
        }
    }

    /// The list of them, in the Drawbridge.
    func switchCoffer() {
        CofferPlaces.look { [weak self] in
            self?.openDrawbridge(on: .coffer)
            self?.drawbridge?.loadViewIfNeeded()
            self?.drawbridge?.open(.coffers)
        }
    }

    func newCoffer() {
        CofferPlaces.look { [weak self] in
            let isCloud = CofferPlaces.cloud != nil
            self?.ask(isCloud ? "New Coffer in iCloud Drive" : "New Coffer on this iPhone", "Make") { name in
                self?.attempt { self?.open(try CofferPlaces.make(name, inCloud: isCloud)) }
            }
        }
    }

    func chooseFolder() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.delegate = self
        picker.directoryURL = CofferPlaces.cloud
        front.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        attempt { open(try CofferPlaces.chosen(url)) }
    }

    // MARK: The menu under the Coffer's name

    func cofferMenu(_ done: @escaping ([UIMenuElement]) -> Void) {
        CofferPlaces.look { [weak self] in
            guard let self else { return done([]) }
            let all = Coffers.all.map { coffer in
                let item = UIAction(title: coffer.name, subtitle: FolderMap.folder(coffer.place), image: UIImage(systemName: "house"), state: coffer.place == self.place ? .on : .off) { [weak self] _ in
                    if coffer.place != self?.place { self?.open(coffer) }
                }
                return item
            }
            done([
                UIMenu(title: "Coffers", options: .displayInline, children: all),
                UIMenu(options: .displayInline, children: [
                    UIAction(title: "New Coffer…", image: UIImage(systemName: "plus")) { [weak self] _ in self?.newCoffer() },
                    UIAction(title: "Open Folder as Coffer…", image: UIImage(systemName: "folder")) { [weak self] _ in self?.chooseFolder() },
                ]),
            ])
        }
    }
}
