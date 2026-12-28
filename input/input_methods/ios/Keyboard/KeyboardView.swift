// The keys: the 26 letters on the chosen base layout (Layouts.swift), two
// pages of signs behind the Diafon logo key, and the few functional keys; the
// digits are on the strip above (StripView). Drawn in one view,
// not one view per key, so a touch between keys still lands on the nearest.
// Characters and the space are emitted on touch down, as on Android: the layout
// has no slide corrections to wait for, fast typists overlap their taps, and a
// touch the system cancels has written its key already. The
// globe is a real UIButton, since the system's input-mode list needs one.
import UIKit

enum Key: Equatable {
    case char(Character), space, backspace, shift, enter, logo, more, globe
}

final class KeyboardView: UIView {
    var onKey: ((Key) -> Void)?

    var layoutCode = "qwerty" { didSet { if layoutCode != oldValue { rebuild() } } }
    var showsGlobe = false { didSet { if showsGlobe != oldValue { rebuild() } } }
    /// The signs instead of the letters (the logo key), and which of their two pages.
    var symbolsPage = false { didSet { if symbolsPage != oldValue { if !symbolsPage { morePage = false }; rebuild() } } }
    var morePage = false { didSet { if morePage != oldValue { rebuild() } } }
    var shifted = false { didSet { if shifted != oldValue { setNeedsDisplay() } } }
    var capsLock = false { didSet { if capsLock != oldValue { setNeedsDisplay() } } }
    var enabledMode = true { didSet { if enabledMode != oldValue { setNeedsDisplay() } } }
    /// The operator keys of the input profile in use: the ones tinted.
    var operatorKeys: Set<Character> = [] { didSet { if operatorKeys != oldValue { setNeedsDisplay() } } }
    var returnLabel = "return" { didSet { if returnLabel != oldValue { setNeedsDisplay() } } }
    /// The return key's symbol, for the field's return key type.
    var returnSymbol = "return.left" { didSet { if returnSymbol != oldValue { setNeedsDisplay() } } }
    /// The mode in use, named on the space bar.
    var spaceLabel = "" { didSet { if spaceLabel != oldValue { setNeedsDisplay() } } }

    let globeButton = UIButton(type: .system)

    /// The measures of the keys. On a phone held upright they are the system
    /// keyboard's own (iOS 26, measured on its Pinyin keyboard): keys 42⅓ points
    /// high, six points apart, the edge keys 6⅔ from the screen's edge, corners of 7,
    /// letters of 25, the first row 52⅓ points under the keyboard's top edge. The rows
    /// stand 52.9 points apart, not the system's 54 (see `phone`).
    struct Metrics: Equatable {
        /// From one row's top to the next one's, and the space between two rows.
        var pitch: CGFloat, vgap: CGFloat
        /// Above the first row, and how much taller the bottom row is than the others.
        var top: CGFloat, last: CGFloat
        /// Between the screen's edge and the half gap of the first key.
        var edge: CGFloat
        /// Between shift or delete and the letters, more than the gap.
        var aside: CGFloat
        var radius: CGFloat, letter: CGFloat, word: CGFloat
        /// How far above the key's middle its label is drawn.
        var lift: CGFloat
        /// The strip above the keys, and the part of it, from the top, its content sits in:
        /// the system rounds the keyboard's top above our view, and the content is centred
        /// between that edge and the keys, not in the strip.
        var strip: CGFloat, content: CGFloat

        // the system gives a keyboard like ours 3⅓ points less at the bottom than its own bottom
        // row takes, and cuts what reaches further: the first row stands where the system's does,
        // the keys keep their height, and the rows stand that much closer (10.6 points apart, not 11.7)
        static let phone = Metrics(pitch: 476.0 / 9, vgap: 476.0 / 9 - 127.0 / 3, top: 0, last: 0, edge: 11.0 / 3, aside: 8,
                                   radius: 7, letter: 25, word: 18, lift: 1.5, strip: 36, content: 26)
        static func loose(_ pitch: CGFloat) -> Metrics {
            Metrics(pitch: pitch, vgap: 6, top: 6, last: 5, edge: 0, aside: 0, radius: 5, letter: 22, word: 16, lift: 0, strip: 44, content: 44)
        }
        var height: CGFloat { top + pitch * CGFloat(KeyboardView.rowCount) - vgap + last + (last > 0 ? 1 : 0) }
    }
    static func metrics(for traits: UITraitCollection, landscape: Bool) -> Metrics {
        if traits.userInterfaceIdiom == .pad { return .loose(landscape ? 62 : 54) }
        return landscape ? .loose(34) : .phone
    }
    var metrics = Metrics.phone { didSet { if metrics != oldValue { globeButton.layer.cornerRadius = metrics.radius; setNeedsLayout() } } }
    static let rowCount = 4

    private struct Slot { let key: Key; var rect: CGRect }
    private var rows: [[(Key, CGFloat)]] = []
    private var slots: [Slot] = []
    private var down: [ObjectIdentifier: Key] = [:]          // touch → the key it is on
    private var repeatTimer: Timer?
    /// The logo touch: where it started (letters or signs), whether it slid off the
    /// key, whether its hold opened the menu.
    private var logoTouch: ObjectIdentifier?
    private var logoFromLetters = false, logoSlid = false, logoHeld = false
    private var logoTimer: Timer?
    /// The logo key held without a slide: the keyboard's one setting opens in the strip.
    var onLogoHold: (() -> Void)?
    private let gap: CGFloat = 6

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        contentMode = .redraw
        globeButton.setImage(UIImage(systemName: "globe"), for: .normal)
        globeButton.tintColor = Theme.ink
        globeButton.backgroundColor = Theme.functional
        globeButton.layer.cornerRadius = metrics.radius
        globeButton.isHidden = true
        globeButton.accessibilityLabel = "next keyboard"
        addSubview(globeButton)
        rebuild()
    }
    required init?(coder: NSCoder) { fatalError() }

    /// The signs, on two pages, in the system keyboard's order (its two sign pages
    /// without the digit row, which is the strip here); the sentence signs on both.
    static let signs = [["-/:;()$&@\"", "[]{}#%^*+=", ".,?!'"],
                        ["_\\|~<>€£¥•", "„“”«»‘’–—…", ".,?!'"]]

    private func rebuild() {
        let letters = Layouts.get(layoutCode).rows
        func keys(_ s: String) -> [(Key, CGFloat)] { s.map { (.char($0), 1) } }
        func sided(_ left: Key, _ s: String) -> [(Key, CGFloat)] {
            let side = max(1, (10 - CGFloat(s.count)) / 2)     // the side keys share what the row leaves
            return [(left, side)] + keys(s) + [(.backspace, side)]
        }
        // the system's bottom row without its emoji key: the signs key as wide as return; the globe,
        // where the system does not show its own, takes half of it
        var bottom: [(Key, CGFloat)] = [(.logo, showsGlobe ? 1.25 : 2.5)]
        if showsGlobe { bottom.append((.globe, 1.25)) }
        bottom += [(.space, 5), (.enter, 2.5)]
        let page = Self.signs[morePage ? 1 : 0]
        rows = symbolsPage
            ? [keys(page[0]), keys(page[1]), [(.more, 1.5)] + page[2].map { (.char($0), 1.4) } + [(.backspace, 1.5)], bottom]
            : [keys(letters[0]), keys(letters[1]), sided(.shift, letters[2]), bottom]
        globeButton.isHidden = !showsGlobe
        setNeedsLayout(); setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        slots.removeAll()
        for (r, row) in rows.enumerated() {
            let total = row.reduce(0) { $0 + $1.1 }
            // a row of more than ten units (Dvorak's third: nine letters, shift, delete) narrows its keys to fit
            let m = metrics
            let unit = (bounds.width - 2 * m.edge) / max(10, total)
            var x = (bounds.width - total * unit) / 2
            let top = m.top + CGFloat(r) * m.pitch
            let h = m.pitch - m.vgap + (r == rows.count - 1 ? m.last : 0)
            for (i, (key, w)) in row.enumerated() {
                var rect = CGRect(x: x + gap / 2, y: top, width: w * unit - gap, height: h)
                // shift, delete and the key of the second signs stand off from the keys between them
                if r == 2, w >= 1.5, row.count > 2 {
                    if i == 0 { rect.size.width -= m.aside }
                    if i == row.count - 1 { rect.origin.x += m.aside; rect.size.width -= m.aside }
                }
                slots.append(Slot(key: key, rect: rect))
                x += w * unit
            }
        }
        if let g = slots.first(where: { $0.key == .globe }) { globeButton.frame = g.rect }
        axDirty = true
        setNeedsDisplay()
    }

    /// The logo key's frame, for the menu that opens from it.
    var logoFrame: CGRect { slots.first { $0.key == .logo }?.rect ?? .zero }
    var spaceFrame: CGRect { slots.first { $0.key == .space }?.rect ?? .zero }

    // MARK: accessibility: one element per key, for VoiceOver and for UI tests

    private func spoken(_ key: Key) -> String {
        switch key {
        case .char(let c): return label(key).isEmpty ? String(c) : label(key)
        case .space: return "space"
        case .backspace: return "delete"
        case .shift: return capsLock ? "caps lock" : "shift"
        case .enter: return returnLabel
        case .logo: return "diafon"
        case .more: return morePage ? "first signs" : "more signs"
        case .globe: return "next keyboard"
        }
    }

    private final class KeyElement: UIAccessibilityElement {
        var activate: (() -> Void)?
        override func accessibilityActivate() -> Bool { activate?(); return true }
    }

    /// Built when asked for (VoiceOver, UI tests), not on every key: a fast typist's
    /// keys must not wait on it.
    private var axDirty = true, axCache: [Any] = []
    override var accessibilityElements: [Any]? {
        get { if axDirty { axCache = buildAccessibility(); axDirty = false }; return axCache }
        set {}
    }

    private func buildAccessibility() -> [Any] {
        slots.map { s -> Any in
            if s.key == .globe { return globeButton }
            let e = KeyElement(accessibilityContainer: self)
            e.accessibilityLabel = s.key == .logo ? (symbolsPage ? "letters" : "signs; hold for the Diafon settings") : spoken(s.key)
            if case .char(let c) = s.key { e.accessibilityIdentifier = "key:\(c)" } else { e.accessibilityIdentifier = "key:" + spoken(s.key) }
            e.accessibilityTraits = .keyboardKey
            e.accessibilityFrameInContainerSpace = s.rect
            e.activate = { [weak self] in
                if s.key == .logo { self?.symbolsPage.toggle(); self?.onKey?(.logo) } else { self?.emit(s.key) }
            }
            return e
        }
    }

    override func setNeedsDisplay() {
        super.setNeedsDisplay()
        axDirty = true                                   // labels follow shift and mode
    }

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: metrics.height) }

    // MARK: drawing

    private func label(_ key: Key) -> String {
        switch key {
        case .char(let c): return shifted || capsLock ? String(c).uppercased() : String(c)
        case .space: return spaceLabel
        case .backspace: return "⌫"
        case .shift: return capsLock ? "⇪" : "⇧"
        case .enter: return returnLabel
        case .logo: return symbolsPage ? "abc" : ""
        case .more: return morePage ? "2/2" : "1/2"
        case .globe: return ""
        }
    }

    private var symbolCache: [String: UIImage] = [:]
    private func symbolImage(_ name: String, _ color: UIColor) -> UIImage? {
        let id = "\(name) \(traitCollection.userInterfaceStyle.rawValue) \(color == Theme.onAccent)"
        if let img = symbolCache[id] { return img }
        let cfg = UIImage.SymbolConfiguration(pointSize: 19, weight: .regular)
        let img = UIImage(systemName: name, withConfiguration: cfg)?.withTintColor(color.resolvedColor(with: traitCollection), renderingMode: .alwaysOriginal)
        symbolCache[id] = img
        return img
    }

    /// The SF Symbol a functional key is drawn with.
    private func symbol(_ key: Key) -> String? {
        switch key {
        case .shift: return capsLock ? "capslock.fill" : shifted ? "shift.fill" : "shift"
        case .backspace: return "delete.left"
        case .enter: return returnSymbol
        default: return nil
        }
    }

    /// The Diafon mark (docs/logo/mark.svg): two dots and the stroke below them.
    static func drawMark(in r: CGRect, color: UIColor) {
        let box = CGRect(x: 222, y: 94, width: 476, height: 712)   // the mark's own bounds
        let s = min(r.width / box.width, r.height / box.height)
        let ox = r.midX - box.midX * s, oy = r.midY - box.midY * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        color.setFill()
        for cx in [322.0, 598.0] as [CGFloat] {
            UIBezierPath(arcCenter: p(cx, 193.2), radius: 99.36 * s, startAngle: 0, endAngle: .pi * 2, clockwise: true).fill()
        }
        let path = UIBezierPath()
        path.move(to: p(528.6, 421.4))
        path.addArc(withCenter: p(579.6, 450.8), radius: 58.88 * s, startAngle: atan2(421.4 - 450.8, 528.6 - 579.6),
                    endAngle: atan2(480.2 - 450.8, 630.6 - 579.6), clockwise: true)
        path.addCurve(to: p(338.0, 737.1), controlPoint1: p(571.9, 588.0), controlPoint2: p(452.2, 692.2))
        path.addArc(withCenter: p(314.7, 673.1), radius: 68.08 * s, startAngle: atan2(737.1 - 673.1, 338.0 - 314.7),
                    endAngle: atan2(609.1 - 673.1, 291.4 - 314.7), clockwise: true)
        path.addCurve(to: p(528.6, 421.4), controlPoint1: p(407.7, 570.0), controlPoint2: p(464.6, 526.1))
        path.close()
        path.fill()
    }

    override func draw(_ rect: CGRect) {
        let pressed = Set(down.values.map { "\($0)" })
        for s in slots where s.key != .globe {
            let functional: Bool
            if case .char = s.key { functional = false } else { functional = s.key != .space }
            let on = s.key == .shift && (shifted || capsLock)
            let fill: UIColor = pressed.contains("\(s.key)") ? Theme.pressed : on ? Theme.accent : functional ? Theme.functional : Theme.key
            Theme.shadow.setFill()
            let radius = metrics.radius
            UIBezierPath(roundedRect: s.rect.offsetBy(dx: 0, dy: 1), cornerRadius: radius).fill()
            fill.setFill()
            UIBezierPath(roundedRect: s.rect, cornerRadius: radius).fill()

            if s.key == .logo {
                // on the signs the key is lit: a tap brings the letters back
                if symbolsPage { Theme.accent.setFill(); UIBezierPath(roundedRect: s.rect, cornerRadius: radius).fill() }
                Self.drawMark(in: s.rect.insetBy(dx: 8, dy: 9), color: symbolsPage ? Theme.onAccent : enabledMode ? Theme.accent : Theme.muted)
                continue
            }
            if s.key == .space {
                // a language's code in the corner, as the system's keyboards name themselves
                let corner = CGRect(x: s.rect.maxX - 6 - 22, y: s.rect.maxY - 4.5 - 12, width: 22, height: 12)
                if !spaceLabel.isEmpty {
                    let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: Theme.muted]
                    let text = spaceLabel as NSString, size = text.size(withAttributes: attrs)
                    text.draw(at: CGPoint(x: corner.maxX - size.width, y: corner.midY - size.height / 2), withAttributes: attrs)
                }
                continue
            }
            var color = on ? Theme.onAccent : Theme.ink
            if let name = symbol(s.key) {
                // the functional keys as symbols, in the letters' ink and weight
                if let img = symbolImage(name, color) {
                    img.draw(at: CGPoint(x: s.rect.midX - img.size.width / 2, y: s.rect.midY - img.size.height / 2))
                }
                continue
            }
            var font = UIFont.systemFont(ofSize: functional ? metrics.word : metrics.letter)
            if case .char(let c) = s.key {
                if operatorKeys.contains(c), let op = Theme.operators[c], enabledMode, !symbolsPage { color = op; font = .systemFont(ofSize: metrics.letter, weight: .semibold) }
            }
            if s.key == .more { font = .systemFont(ofSize: 15) }
            let text = label(s.key) as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            let size = text.size(withAttributes: attrs)
            // a letter sits a little above the key's middle, as the system's
            text.draw(at: CGPoint(x: s.rect.midX - size.width / 2, y: s.rect.midY - size.height / 2 - metrics.lift), withAttributes: attrs)
        }
    }

    // MARK: touches

    /// The key under a point, or the nearest one in its row.
    private func slot(at p: CGPoint) -> Int? {
        layoutIfNeeded()
        if let i = slots.firstIndex(where: { $0.rect.insetBy(dx: -gap / 2, dy: -metrics.vgap / 2).contains(p) }) { return i }
        // the row is the nearest one, so the strips above the first row and below the last are no dead
        // ground; in it the nearest key, so neither is the space beside shift and delete
        guard let near = slots.min(by: { abs($0.rect.midY - p.y) < abs($1.rect.midY - p.y) }) else { return nil }
        func away(_ i: Int) -> CGFloat { max(slots[i].rect.minX - p.x, p.x - slots[i].rect.maxX, 0) }
        return slots.indices.filter { abs(slots[$0].rect.midY - near.rect.midY) < 1 }.min { away($0) < away($1) }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let i = slot(at: t.location(in: self)) else { continue }
            let key = slots[i].key
            down[ObjectIdentifier(t)] = key
            switch key {
            case .logo:
                // as the system's 123 key: the signs come up at once, so a slide can
                // pick one
                logoTouch = ObjectIdentifier(t)
                logoFromLetters = !symbolsPage
                logoSlid = false
                logoHeld = false
                if logoFromLetters { symbolsPage = true }
                logoTimer?.invalidate()
                logoTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { [weak self] _ in
                    guard let self, self.logoTouch != nil, !self.logoSlid else { return }
                    self.logoHeld = true
                    if self.logoFromLetters { self.symbolsPage = false }      // a hold is no visit to the signs
                    self.onLogoHold?()
                }
            case .backspace:
                emit(key)
                repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
                    self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { _ in self?.emit(.backspace) }
                }
            case .globe: break
            default: emit(key)
            }
        }
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first(where: { ObjectIdentifier($0) == logoTouch }) else { return }
        let p = t.location(in: self)
        guard let i = slot(at: p) else { return }
        let key = slots[i].key
        if key != .logo { logoSlid = true }
        if down[ObjectIdentifier(t)] != key { down[ObjectIdentifier(t)] = key; setNeedsDisplay() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { release(touches, fire: true) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { release(touches, fire: false) }

    private func release(_ touches: Set<UITouch>, fire: Bool) {
        if !fire { Trace.log("touches cancelled: \(touches.compactMap { down[ObjectIdentifier($0)] })") }
        for t in touches {
            let id = ObjectIdentifier(t)
            guard let key = down.removeValue(forKey: id) else { continue }
            if id == logoTouch {
                logoTouch = nil
                logoTimer?.invalidate(); logoTimer = nil
                if logoHeld {
                    logoHeld = false                      // the hold opened the setting: nothing else
                } else if logoSlid {
                    // a slide from the logo: the key let go on, once, then back where it started
                    if logoFromLetters { symbolsPage = false }
                    if fire, case .char = key { emit(key) }
                    if fire, key == .space || key == .enter || key == .backspace { emit(key) }
                } else if !logoFromLetters {
                    symbolsPage = false                   // a tap on abc: the letters back
                    onKey?(.logo)
                } else {
                    onKey?(.logo)                         // a tap: the signs stay up
                }
                continue
            }
            if key == .backspace { repeatTimer?.invalidate(); repeatTimer = nil }
        }
        setNeedsDisplay()
    }

    private func emit(_ key: Key) {
        UIDevice.current.playInputClick()
        onKey?(key)
    }
}

/// Input clicks play only from a view that says it wants them.
final class KeyboardInputView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}
