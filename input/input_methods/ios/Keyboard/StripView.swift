// The strip above the keys, the keyboard's top row. Between words it is the
// digit row; inside a word, once the word names something (its emoji), the
// suggestions take the digits' place, and a tap puts one in the word's place.
// A key at the strip's end then switches between the two (123, or the first
// emoji), so a tone can always be typed; the side chosen last stays.
// With text selected in the app the digits stay, and the key at the end
// converts the selection to Diafon.
import UIKit

final class StripView: UIView {
    enum Content: Equatable {
        /// The digit row; with a word's first emoji, the key at the end that brings its emoji back.
        case digits(String?)
        /// A word's emoji, and the key at the end that brings the digits back.
        case emoji([String])
        /// The digit row, and the key at the end that converts the selection.
        case convert
        /// The keyboard's one setting (the logo key held): whether a y, q or w after a letter
        /// that does not take it writes itself (true) or nothing.
        case setting(Bool)
    }

    var onDigit: ((Character) -> Void)?
    var onEmoji: ((String) -> Void)?
    var onConvert: (() -> Void)?
    /// The key at the strip's end: the other side (digits, emoji), or the conversion.
    var onSwitch: (() -> Void)?
    /// The setting's row was tapped: the other choice.
    var onSetting: (() -> Void)?
    private let setting = UIButton(type: .system)

    private let digits = DigitRow()
    private let scroll = UIScrollView()
    private let row = UIStackView()
    private let other = UIButton(type: .system)
    private var digitsEnd: NSLayoutConstraint!, scrollEnd: NSLayoutConstraint!
    private var shown: Content?
    /// What the strip shows now.
    var content: Content? { shown }
    /// Set by the controller, with the keys' measures (KeyboardView.Metrics).
    static var height: CGFloat = 44
    private static let otherWidth: CGFloat = 44

    override init(frame: CGRect) {
        super.init(frame: frame)
        digits.onDigit = { [weak self] d in UIDevice.current.playInputClick(); self?.onDigit?(d) }
        scroll.showsHorizontalScrollIndicator = false
        if #available(iOS 26.0, *) {                  // no blur over the content at the edges
            for e in [scroll.topEdgeEffect, scroll.bottomEdgeEffect, scroll.leftEdgeEffect, scroll.rightEdgeEffect] { e.isHidden = true }
        }
        row.axis = .horizontal
        row.spacing = 6
        row.alignment = .center
        other.tintColor = Theme.ink
        other.accessibilityIdentifier = "strip:switch"
        other.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            UIDevice.current.playInputClick()
            if self.shown == .convert { self.onConvert?() } else { self.onSwitch?() }
        }, for: .touchDown)
        setting.tintColor = Theme.ink
        setting.titleLabel?.font = .systemFont(ofSize: 14)
        setting.titleLabel?.adjustsFontSizeToFitWidth = true
        setting.titleLabel?.minimumScaleFactor = 0.7
        setting.accessibilityIdentifier = "strip:setting"
        setting.isHidden = true
        setting.addAction(UIAction { [weak self] _ in UIDevice.current.playInputClick(); self?.onSetting?() }, for: .touchUpInside)
        for v in [digits, scroll, other, setting] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        digitsEnd = digits.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3)
        scrollEnd = scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6)
        row.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            setting.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            setting.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            setting.topAnchor.constraint(equalTo: topAnchor),
            setting.bottomAnchor.constraint(equalTo: bottomAnchor),
            digits.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            digitsEnd,
            other.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3),
            other.widthAnchor.constraint(equalToConstant: Self.otherWidth),
            other.topAnchor.constraint(equalTo: topAnchor),
            other.bottomAnchor.constraint(equalTo: bottomAnchor),
            digits.topAnchor.constraint(equalTo: topAnchor),
            digits.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            scrollEnd,
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
        show(.digits(nil))
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ content: Content) {
        guard content != shown else { return }        // the digits keep their touch between keys
        shown = content
        var onDigits = false, switchTo: String? = nil
        if case .digits(let e) = content { onDigits = true; switchTo = e }
        if case .emoji = content { switchTo = "123" }
        let converts = content == .convert
        if converts { onDigits = true }
        var sets = false
        if case .setting(let plain) = content {
            sets = true
            // the keys and what they write now; a tap takes the other choice
            let t = NSMutableAttributedString(string: "y q w after a letter with no such mark:  ", attributes: [.foregroundColor: Theme.muted])
            t.append(NSAttributedString(string: plain ? "tw → tw" : "tw → t", attributes: [.foregroundColor: Theme.accent, .font: UIFont.systemFont(ofSize: 15, weight: .semibold)]))
            setting.setAttributedTitle(t, for: .normal)
            setting.accessibilityLabel = plain ? "a mark key the letter does not take writes its letter; tap to make it write nothing"
                                               : "a mark key the letter does not take writes nothing; tap to make it write its letter"
        }
        setting.isHidden = !sets
        digits.isHidden = !onDigits || sets
        scroll.isHidden = onDigits || sets
        let end = switchTo != nil || converts
        other.isHidden = !end
        other.setTitle(switchTo, for: .normal)
        other.setImage(converts ? Self.convertImage : nil, for: .normal)
        other.tintColor = converts ? Theme.accent : Theme.ink
        other.accessibilityIdentifier = converts ? "strip:convert" : "strip:switch"
        if converts {
            other.accessibilityLabel = "convert the selection to Diafon"
        } else if switchTo != nil {
            other.titleLabel?.font = .systemFont(ofSize: onDigits ? 24 : 15)
            other.accessibilityLabel = onDigits ? "emoji" : "digits"
        }
        digitsEnd.constant = end ? -(3 + Self.otherWidth) : -3
        scrollEnd.constant = end ? -(3 + Self.otherWidth) : -6
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        switch content {
        case .digits, .convert, .setting: break
        case .emoji(let list):
            for e in list { row.addArrangedSubview(emojiChip(e) { [weak self] in self?.onEmoji?(e) }) }
        }
        scroll.contentOffset = .zero
    }

    private func emojiChip(_ e: String, tap: @escaping () -> Void) -> UIView {
        let c = EmojiChip(e)
        c.addAction(UIAction { _ in tap() }, for: .touchUpInside)
        return c
    }

    /// An arrow and the Diafon mark: the selection, to Diafon. A template, tinted by the key.
    private static let convertImage: UIImage = {
        let size = CGSize(width: 38, height: 24)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let cfg = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
            if let arrow = UIImage(systemName: "arrow.right", withConfiguration: cfg)?.withTintColor(.black, renderingMode: .alwaysOriginal) {
                arrow.draw(at: CGPoint(x: 0, y: (size.height - arrow.size.height) / 2))
            }
            KeyboardView.drawMark(in: CGRect(x: 20, y: 0, width: 18, height: size.height), color: .black)
        }.withRenderingMode(.alwaysTemplate)
    }()
}

/// An emoji of the strip: a label and nothing else. A system button draws its title
/// through effects of its own, and on a phone they left the emoji blurred.
final class EmojiChip: UIControl {
    private let label = UILabel()

    init(_ e: String) {
        super.init(frame: .zero)
        label.text = e
        label.font = .systemFont(ofSize: StripView.height < 40 ? 24 : 26)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        layer.cornerRadius = 6
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            heightAnchor.constraint(equalToConstant: min(38, StripView.height - 2)),
        ])
        isAccessibilityElement = true
        accessibilityLabel = e
        accessibilityTraits = .button
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? Theme.pressed : .clear }
    }
}

/// The digits, as keys: every touch is a key on touch down, any number of
/// fingers at once and the same digit as fast as it comes (a UIButton turns a
/// quick second tap into a repeat event and takes one finger at a time).
final class DigitRow: UIView {
    var onDigit: ((Character) -> Void)?
    private let digits = Array("1234567890")
    private var down: [ObjectIdentifier: Int] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        contentMode = .redraw
    }
    required init?(coder: NSCoder) { fatalError() }

    private func cell(_ i: Int) -> CGRect {
        let w = bounds.width / CGFloat(digits.count)
        return CGRect(x: CGFloat(i) * w, y: 0, width: w, height: bounds.height)
    }

    override func draw(_ rect: CGRect) {
        let pressed = Set(down.values)
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 20), .foregroundColor: Theme.ink]
        for (i, d) in digits.enumerated() {
            let r = cell(i)
            if pressed.contains(i) {
                Theme.pressed.setFill()
                UIBezierPath(roundedRect: r.insetBy(dx: 3, dy: 4), cornerRadius: 6).fill()
            }
            let text = String(d) as NSString
            let size = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2), withAttributes: attrs)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let x = t.location(in: self).x
            let i = max(0, min(digits.count - 1, Int(x / max(1, bounds.width) * CGFloat(digits.count))))
            down[ObjectIdentifier(t)] = i
            onDigit?(digits[i])
        }
        setNeedsDisplay()
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
    private func lift(_ touches: Set<UITouch>) {
        for t in touches { down.removeValue(forKey: ObjectIdentifier(t)) }
        setNeedsDisplay()
    }

    // one element per digit, for VoiceOver and the UI tests (key:1 …)
    private final class DigitElement: UIAccessibilityElement {
        var activate: (() -> Void)?
        override func accessibilityActivate() -> Bool { activate?(); return true }
    }
    // kept between calls and rebuilt only when the row is laid out anew: a list made afresh on
    // every call is freed before the system reads it (the UI test then finds only the last digit)
    private var axCache: [Any] = [], axWidth: CGFloat = -1
    override var accessibilityElements: [Any]? {
        get {
            if axWidth != bounds.width || axCache.isEmpty {
                axWidth = bounds.width
                axCache = digits.enumerated().map { i, d in
                    let e = DigitElement(accessibilityContainer: self)
                    e.accessibilityLabel = String(d)
                    e.accessibilityIdentifier = "key:\(d)"
                    e.accessibilityTraits = .keyboardKey
                    e.accessibilityFrameInContainerSpace = cell(i)
                    e.activate = { [weak self] in self?.onDigit?(d) }
                    return e
                }
            }
            return axCache
        }
        set {}
    }
}
