// The strip above the keys, the keyboard's top row. Between words it is the
// digit row; inside a word, once the word names something (its emoji), the
// suggestions take the digits' place, and a tap puts one in the word's place.
// A key at the strip's end then switches between the two (123, or the first
// emoji), so a tone can always be typed; the side chosen last stays.
// With text selected in the app the digits stay, and the key at the end
// converts the selection to Diafon; a selected word with its emoji or link
// (`ezvan 🤷`) is shown instead, and the key at the end saves it as the
// person's own word (OwnWords).
import UIKit

final class StripView: UIView {
    enum Content: Equatable {
        /// The digit row; with a word's first emoji, the key at the end that brings its emoji back.
        case digits(String?)
        /// A word's emoji, and the key at the end that brings the digits back.
        case emoji([String])
        /// The digit row, and the key at the end that converts the selection.
        case convert
        /// A word and its emoji or link, selected: the key at the end saves it; saved, a tick stands there.
        case save(String, Bool)
    }

    var onDigit: ((Character) -> Void)?
    var onEmoji: ((String) -> Void)?
    var onConvert: (() -> Void)?
    var onSave: (() -> Void)?
    /// The key at the strip's end: the other side (digits, emoji), or the conversion.
    var onSwitch: (() -> Void)?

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
    /// The part of the strip, from its top, the content sits in (Metrics.content).
    static var content: CGFloat = 44 { didSet { if content != oldValue { NotificationCenter.default.post(name: contentChanged, object: nil) } } }
    private static let contentChanged = Notification.Name("StripView.content")
    private var heights: [NSLayoutConstraint] = []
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
            if self.shown == .convert { self.onConvert?() } else if case .save(_, let done)? = self.shown { if !done { self.onSave?() } } else { self.onSwitch?() }
        }, for: .touchDown)
        for v in [digits, scroll, other] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        digitsEnd = digits.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3)
        scrollEnd = scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6)
        row.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            digits.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            digitsEnd,
            other.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3),
            other.widthAnchor.constraint(equalToConstant: Self.otherWidth),
            other.topAnchor.constraint(equalTo: topAnchor),
            digits.topAnchor.constraint(equalTo: topAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            scrollEnd,
            scroll.topAnchor.constraint(equalTo: topAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
        heights = [other, digits, scroll].map { $0.heightAnchor.constraint(equalToConstant: Self.content) }
        NSLayoutConstraint.activate(heights)
        scroll.clipsToBounds = false                  // an emoji is a little taller than its line
        NotificationCenter.default.addObserver(forName: Self.contentChanged, object: nil, queue: .main) { [weak self] _ in
            self?.heights.forEach { $0.constant = Self.content }
        }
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
        digits.isHidden = !onDigits
        scroll.isHidden = onDigits
        var saves: Bool? = nil
        if case .save(_, let done) = content { saves = done }
        let end = switchTo != nil || converts || saves != nil
        other.isHidden = !end
        other.setTitle(switchTo, for: .normal)
        let symbol = UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)
        other.setImage(converts ? Self.convertImage : saves.map { UIImage(systemName: $0 ? "checkmark.circle.fill" : "plus.circle.fill", withConfiguration: symbol) } ?? nil, for: .normal)
        other.tintColor = converts || saves != nil ? Theme.accent : Theme.ink
        other.accessibilityIdentifier = converts ? "strip:convert" : saves != nil ? "strip:save" : "strip:switch"
        if converts {
            other.accessibilityLabel = "convert the selection to Diafon"
        } else if let saves {
            other.accessibilityLabel = saves ? "saved as a custom emoji trigger" : "save as a custom emoji trigger"
        } else if switchTo != nil {
            other.titleLabel?.font = .systemFont(ofSize: onDigits ? 24 : 15)
            other.accessibilityLabel = onDigits ? "emoji" : "digits"
        }
        digitsEnd.constant = end ? -(3 + Self.otherWidth) : -3
        scrollEnd.constant = end ? -(3 + Self.otherWidth) : -6
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        switch content {
        case .digits, .convert: break
        case .save(let text, _):
            let l = UILabel()
            l.text = text
            l.font = .systemFont(ofSize: 17)
            l.textColor = Theme.ink
            row.addArrangedSubview(l)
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
        let shown = OwnWords.label(e)                 // a link shows as a short name (GIF, its site)
        label.text = shown
        label.font = shown == e ? .systemFont(ofSize: StripView.height < 40 ? 24 : 26) : .systemFont(ofSize: 15, weight: .semibold)
        if shown != e { label.textColor = Theme.accent }
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        layer.cornerRadius = 6
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            heightAnchor.constraint(equalToConstant: min(38, StripView.content)),
        ])
        isAccessibilityElement = true
        accessibilityLabel = shown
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
