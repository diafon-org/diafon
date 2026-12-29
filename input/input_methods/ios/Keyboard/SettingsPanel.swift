// The keyboard's settings, in the keyboard's place while the logo key is held:
// a title, a Done key, and a row per setting (one so far). Built when first
// opened, so typing never pays for it.
import UIKit

final class SettingsPanel: UIView {
    /// Done was tapped.
    var onDone: (() -> Void)?
    /// The switch was turned: whether a mark key the letter does not take writes its letter.
    var onPlainUnused: ((Bool) -> Void)?

    private let toggle = UISwitch()
    private let example = UILabel()

    var plainUnused: Bool = true {
        didSet {
            toggle.isOn = plainUnused
            example.text = plainUnused ? "tw → tw" : "tw → t    tww → tw"
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        let title = UILabel()
        title.text = "Diafon"
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.textColor = Theme.ink
        let done = UIButton(type: .system)
        done.setTitle("Done", for: .normal)
        done.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        done.tintColor = Theme.accent
        done.accessibilityIdentifier = "setting:done"
        done.addAction(UIAction { [weak self] _ in UIDevice.current.playInputClick(); self?.onDone?() }, for: .touchUpInside)

        let card = UIView()
        card.backgroundColor = Theme.key
        card.layer.cornerRadius = 10
        let name = UILabel()
        name.text = "y, q, w write themselves after a letter that takes no such mark"
        name.font = .systemFont(ofSize: 15)
        name.textColor = Theme.ink
        name.numberOfLines = 0
        example.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        example.textColor = Theme.accent
        toggle.onTintColor = Theme.accent
        toggle.accessibilityIdentifier = "setting:plainUnused"
        toggle.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            UIDevice.current.playInputClick()
            self.plainUnused = self.toggle.isOn
            self.onPlainUnused?(self.toggle.isOn)
        }, for: .valueChanged)
        toggle.setContentHuggingPriority(.required, for: .horizontal)
        toggle.setContentCompressionResistancePriority(.required, for: .horizontal)

        for v in [title, done, card] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        for v in [name, example, toggle] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(v) }
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            title.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            done.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            done.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            card.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 12),
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            name.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            name.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            name.trailingAnchor.constraint(equalTo: toggle.leadingAnchor, constant: -12),
            example.topAnchor.constraint(equalTo: name.bottomAnchor, constant: 4),
            example.leadingAnchor.constraint(equalTo: name.leadingAnchor),
            example.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10),
            toggle.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            toggle.centerYAnchor.constraint(equalTo: card.centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}
