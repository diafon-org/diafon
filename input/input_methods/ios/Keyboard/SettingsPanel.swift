// The settings, inside the keyboard: without full access a keyboard shares no
// storage with its app, so this is where they are set (a hold on the logo
// key): the layout, the tones, the capital and how the tail is shown. What is
// written is no setting: each language is a keyboard in the system's list.
import UIKit

final class SettingsPanel: UIView {
    var onDone: (() -> Void)?

    private let prefs = Prefs.shared
    private let stack = UIStackView()
    private let layoutPicker = UISegmentedControl(items: Layouts.all.map(\.label))
    private let sample = UILabel()
    private let tones = UISwitch(), autoCaps = UISwitch(), marked = UISwitch()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Theme.board

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor), scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor), scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -12),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -24),
        ])

        let title = UILabel()
        title.text = prefs.label()
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.textColor = Theme.ink
        let done = UIButton(type: .system)
        done.setTitle("Done", for: .normal)
        done.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        done.tintColor = Theme.accent
        done.addAction(UIAction { [weak self] _ in self?.onDone?() }, for: .touchUpInside)
        stack.addArrangedSubview(hrow([title, UIView(), done]))

        stack.addArrangedSubview(caption("Each language is a keyboard of its own: add them in Settings, under Keyboards, and switch with the globe."))

        sample.numberOfLines = 0
        sample.font = Theme.serif(17)
        sample.textColor = Theme.ink
        stack.addArrangedSubview(sample)

        layoutPicker.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.prefs.layout = Layouts.all[self.layoutPicker.selectedSegmentIndex].code
        }, for: .valueChanged)
        stack.addArrangedSubview(caption("Layout"))
        stack.addArrangedSubview(layoutPicker)

        stack.addArrangedSubview(toggle(tones, "Tones") { [weak self] in self?.prefs.tones = $0; self?.refresh() })
        stack.addArrangedSubview(toggle(autoCaps, "Capital at a sentence start") { [weak self] in self?.prefs.autoCaps = $0 })
        stack.addArrangedSubview(toggle(marked, "Underline what is being typed (Contacts and some other apps drop it on Done)") { [weak self] in self?.prefs.tailMode = $0 ? .marked : .replace })
        let hint = caption("Turn this off if an app duplicates or drops letters while you type.")
        hint.numberOfLines = 0
        stack.addArrangedSubview(hint)

        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    func refresh() {
        let text = Diafon.shared.stages[prefs.language]?.sample ?? ""    // the language's own sample: the keys for it, and what they write
        sample.text = text.isEmpty ? "" : "\(Diafon.shared.keys(for: text))  →  \(prefs.writer()(text))"
        layoutPicker.selectedSegmentIndex = Layouts.all.firstIndex { $0.code == prefs.layout } ?? 0
        tones.isOn = prefs.tones
        autoCaps.isOn = prefs.autoCaps
        marked.isOn = prefs.tailMode == .marked
    }

    private func hrow(_ views: [UIView]) -> UIStackView {
        let s = UIStackView(arrangedSubviews: views)
        s.axis = .horizontal
        s.alignment = .center
        s.spacing = 8
        return s
    }

    private func caption(_ s: String) -> UILabel {
        let l = UILabel()
        l.text = s
        l.font = .systemFont(ofSize: 13)
        l.textColor = Theme.muted
        l.numberOfLines = 0
        return l
    }

    private func toggle(_ sw: UISwitch, _ text: String, _ changed: @escaping (Bool) -> Void) -> UIView {
        let l = UILabel()
        l.text = text
        l.font = .systemFont(ofSize: 15)
        l.textColor = Theme.ink
        l.numberOfLines = 0
        sw.onTintColor = Theme.accent
        sw.addAction(UIAction { _ in changed(sw.isOn) }, for: .valueChanged)
        return hrow([l, UIView(), sw])
    }
}
