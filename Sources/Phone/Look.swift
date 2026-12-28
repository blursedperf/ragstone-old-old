import UIKit

/// Sizes and small parts that the phone's screens share.
enum Look {
    static let barHeight: CGFloat = 48

    /// Follows the text size chosen in the phone's Settings.
    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont { UIFontMetrics.default.scaledFont(for: .systemFont(ofSize: size, weight: weight), maximumPointSize: size * 1.6) }

    static func symbol(_ name: String, _ size: CGFloat = 17, _ weight: UIImage.SymbolWeight = .regular) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))
    }

    static func button(_ name: String, _ label: String, _ work: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system, primaryAction: UIAction { _ in work() })
        button.setImage(symbol(name), for: .normal)
        button.accessibilityLabel = label
        NSLayoutConstraint.activate([button.widthAnchor.constraint(equalToConstant: 44), button.heightAnchor.constraint(equalToConstant: 44)])
        return button
    }

    static func label(_ text: String, _ font: UIFont, _ color: UIColor, lines: Int = 1) -> UILabel {
        let label = UILabel()
        (label.text, label.font, label.textColor, label.numberOfLines) = (text, font, color, lines)
        return label
    }

    /// A line as thin as the screen can show.
    static func line() -> UIView {
        let line = UIView()
        line.heightAnchor.constraint(equalToConstant: 1 / max(UITraitCollection.current.displayScale, 1)).isActive = true
        return line
    }
}

extension UIView {
    /// Adds views that are placed by constraints.
    func add(_ views: UIView...) {
        for view in views {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
    }

    func fill(_ parent: UIView) {
        parent.add(self)
        NSLayoutConstraint.activate([topAnchor.constraint(equalTo: parent.topAnchor), bottomAnchor.constraint(equalTo: parent.bottomAnchor),
                                     leadingAnchor.constraint(equalTo: parent.leadingAnchor), trailingAnchor.constraint(equalTo: parent.trailingAnchor)])
    }
}

extension UIViewController {
    func tell(_ title: String, _ message: String = "") {
        let alert = UIAlertController(title: title, message: message.isEmpty ? nil : message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        front.present(alert, animated: true)
    }

    func confirm(_ title: String, _ message: String, _ button: String, isDestructive: Bool = false, _ work: @escaping () -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: button, style: isDestructive ? .destructive : .default) { _ in work() })
        front.present(alert, animated: true)
    }

    func ask(_ title: String, _ button: String, _ text: String = "", _ done: @escaping (String) -> Void) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = text
            field.clearButtonMode = .whileEditing
            field.accessibilityLabel = title
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: button, style: .default) { [weak alert] _ in done(alert?.textFields?.first?.text ?? "") })
        front.present(alert, animated: true)
    }

    /// Whatever is on top now, which is what can show something else.
    var front: UIViewController {
        var top = self
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }
}
