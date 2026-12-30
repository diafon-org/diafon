// The keyboard's settings, in the keyboard's place while the logo key is held:
// a title, a Done key, a row per setting (one so far), and the person's own
// words (OwnWords), each with a key that removes it. Built when first opened,
// so typing never pays for it.
import UIKit

final class SettingsPanel: UIView {
    /// Done was tapped.
    var onDone: (() -> Void)?
    /// The switch was turned: whether a mark key the letter does not take writes its letter.
    var onPlainUnused: ((Bool) -> Void)?

    private let toggle = UISwitch()
    private let words = UIStackView()
    private let wordsScroll = UIScrollView()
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

        words.axis = .vertical
        words.spacing = 2
        words.translatesAutoresizingMaskIntoConstraints = false
        wordsScroll.addSubview(words)
        for v in [title, done, card, wordsScroll] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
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
            wordsScroll.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 8),
            wordsScroll.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            wordsScroll.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            wordsScroll.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            words.topAnchor.constraint(equalTo: wordsScroll.contentLayoutGuide.topAnchor),
            words.bottomAnchor.constraint(equalTo: wordsScroll.contentLayoutGuide.bottomAnchor),
            words.leadingAnchor.constraint(equalTo: wordsScroll.frameLayoutGuide.leadingAnchor, constant: 12),
            words.trailingAnchor.constraint(equalTo: wordsScroll.frameLayoutGuide.trailingAnchor, constant: -4),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    /// The custom emoji triggers as they stand now and, after them, how one is made.
    func reloadWords() {
        words.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let all = OwnWords.all
        let head = UILabel()
        head.font = .systemFont(ofSize: 13)
        head.textColor = Theme.muted
        head.numberOfLines = 0
        head.text = "Custom emoji triggers"
        words.addArrangedSubview(head)
        for (word, values) in all {
            let line = UIStackView()
            line.axis = .horizontal
            line.spacing = 8
            line.alignment = .center
            let text = UILabel()
            text.font = .systemFont(ofSize: 16)
            text.textColor = Theme.ink
            text.text = word + "  " + values.map(OwnWords.label).joined(separator: " ")
            text.lineBreakMode = .byTruncatingTail
            let remove = UIButton(type: .system)
            remove.setImage(UIImage(systemName: "minus.circle"), for: .normal)
            remove.tintColor = Theme.muted
            remove.accessibilityLabel = "remove " + word
            remove.accessibilityIdentifier = "own:remove:" + word
            remove.setContentHuggingPriority(.required, for: .horizontal)
            remove.widthAnchor.constraint(equalToConstant: 40).isActive = true
            remove.heightAnchor.constraint(equalToConstant: 30).isActive = true
            remove.addAction(UIAction { [weak self] _ in
                UIDevice.current.playInputClick()
                OwnWords.remove(word)
                self?.reloadWords()
            }, for: .touchUpInside)
            line.addArrangedSubview(text)
            line.addArrangedSubview(remove)
            words.addArrangedSubview(line)
        }
        let how = UILabel()
        how.font = .systemFont(ofSize: 13)
        how.textColor = Theme.muted
        how.numberOfLines = 0
        how.text = "To add one, write a word in any text with its emoji or a link after it (ezvan 🤷), select both and tap + above the keys. Typing the word then offers them first."
        how.accessibilityIdentifier = "own:how"
        words.addArrangedSubview(how)
    }
}
