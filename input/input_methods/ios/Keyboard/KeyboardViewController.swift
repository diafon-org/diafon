// The keyboard extension: keys in, the streaming rule (Session), the app's
// text field out through the text document proxy. Everything that decides
// what the editor shows is in Session, checked on a Mac
// (tests/test_ios_session.py); this file only wires it to UIKit.
import UIKit

/// A debug build's trace of every edit and what the host said before it
/// (Library/Caches/trace.log in the keyboard's container, read with devicectl).
enum Trace {
    #if DEBUG
    private static let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("trace.log")
    private static var lines: [String] = []
    private static let start = Date()
    static func log(_ s: @autoclosure () -> String) {
        lines.append(String(format: "%7.3f ", Date().timeIntervalSince(start)) + s())
        if lines.count > 600 { lines.removeFirst(lines.count - 600) }
        if let url { try? lines.joined(separator: "\n").write(to: url, atomically: false, encoding: .utf8) }
    }
    #else
    static func log(_ s: @autoclosure () -> String) {}
    #endif
    static func q(_ t: String?) -> String {
        guard let t else { return "nil" }
        return "\"" + t.suffix(16).unicodeScalars.map { $0.isASCII && $0.value >= 32 ? String($0) : String(format: "<%04X>", $0.value) }.joined() + "\""
    }
}

/// The host's text field, as Session needs it.
final class ProxySink: TextSink {
    weak var controller: UIInputViewController?
    init(_ controller: UIInputViewController) { self.controller = controller }
    private var proxy: UITextDocumentProxy? { controller?.textDocumentProxy }
    func insertText(_ text: String) { Trace.log("insert \(Trace.q(text)) ctx \(Trace.q(proxy?.documentContextBeforeInput))"); proxy?.insertText(text) }
    func deleteBackward() { Trace.log("delete ctx \(Trace.q(proxy?.documentContextBeforeInput))"); proxy?.deleteBackward() }
    func setMarkedText(_ text: String) { Trace.log("mark \(Trace.q(text)) ctx \(Trace.q(proxy?.documentContextBeforeInput))"); proxy?.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0)) }
    func unmarkText() { Trace.log("unmark ctx \(Trace.q(proxy?.documentContextBeforeInput))"); proxy?.unmarkText() }
    /// An empty field gives no context (nil) rather than "", which reads as unknown and
    /// keeps a tail the app cleared (a search field's ✕); with no text at all it is "".
    var contextBefore: String? {
        guard let proxy else { return nil }
        if let before = proxy.documentContextBeforeInput { return before }
        return proxy.hasText ? nil : ""
    }
}

final class KeyboardViewController: UIInputViewController {
    private let prefs = Prefs.shared
    private lazy var session: Session = {
        let prefs = self.prefs
        return Session(sink: ProxySink(self), mode: prefs.tailMode, render: prefs.renderer(), stream: { prefs.stream($0) })
    }()
    private let keys = KeyboardView()
    private let strip = StripView()
    private var height: NSLayoutConstraint?, stripHeight: NSLayoutConstraint?
    private var shifted = false, capsLock = false
    private var lastShiftTap = Date.distantPast, lastSpaceAt = Date.distantPast
    /// The strip shows an emoticon's emoji (:D <3): a pick replaces what was typed since the space.
    private var emoticon = false
    /// The settings, in the keys' place while open (the logo key was held); made when first asked for.
    private var panel: SettingsPanel?
    private var settingOpen: Bool { panel?.isHidden == false }
    /// The emoji picked last and when: next to an emoji with no list kept, it is offered
    /// again at once, before the host's context has it.
    private var picked: (emoji: String, at: Date)?
    /// The list on the strip, and the list an emoji was picked from: that one stays as it
    /// was, in its order, to pick from again and again (🤷😅🤷), through single spaces and
    /// the backspace, until two spaces in a row, Return or a letter or sign typed.
    private var offered: [String] = []
    private var kept: [String] = []
    private var observer: NSObjectProtocol?

    /// Keys at the screen's edges answer at once, not after the system's edge gestures.
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    override func loadView() {
        view = KeyboardInputView(frame: .zero, inputViewStyle: .keyboard)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // the joiner in a long consonant is drawn fused only by the Diafon fonts; in
        // the fonts of the apps the keyboard types into it misplaces the marks
        if prefs.join { prefs.join = false }
        view.backgroundColor = .clear                 // the system's own keyboard backdrop shows through
        for v in [strip, keys] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(v) }
        let stripHeight = strip.heightAnchor.constraint(equalToConstant: StripView.height)
        self.stripHeight = stripHeight
        NSLayoutConstraint.activate([
            strip.topAnchor.constraint(equalTo: view.topAnchor),
            strip.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stripHeight,
            keys.topAnchor.constraint(equalTo: strip.bottomAnchor),
            keys.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keys.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keys.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        keys.onKey = { [weak self] in self?.key($0) }
        keys.globeButton.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        strip.onDigit = { [weak self] d in self?.key(.char(d)) }
        strip.onSwitch = { [weak self] in guard let self else { return }; self.prefs.stripDigits.toggle(); self.refresh() }
        strip.onEmoji = { [weak self] e in self?.pickEmoji(e) }
        strip.onConvert = { [weak self] in self?.convertSelection() }
        strip.onSave = { [weak self] in
            guard let self, let own = self.textDocumentProxy.selectedText.flatMap(OwnWords.parse) else { return }
            OwnWords.save(own.word, own.values)
            self.refresh()
        }
        keys.onLogoHold = { [weak self] in self?.openSettings() }
        observer = NotificationCenter.default.addObserver(forName: Prefs.changed, object: nil, queue: .main) { [weak self] _ in
            self?.prefsChanged()
        }
    }

    deinit { observer.map(NotificationCenter.default.removeObserver) }

    private func openSettings() {
        if panel == nil {
            let p = SettingsPanel()
            p.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(p)
            NSLayoutConstraint.activate([
                p.topAnchor.constraint(equalTo: strip.topAnchor),      // the whole keyboard: no digit row over the settings
                p.leadingAnchor.constraint(equalTo: keys.leadingAnchor),
                p.trailingAnchor.constraint(equalTo: keys.trailingAnchor),
                p.bottomAnchor.constraint(equalTo: keys.bottomAnchor),
            ])
            p.onDone = { [weak self] in self?.closeSettings() }
            p.onPlainUnused = { [weak self] on in self?.prefs.plainUnused = on }
            panel = p
        }
        panel?.plainUnused = prefs.plainUnused
        panel?.reloadWords()
        panel?.isHidden = false
        keys.isHidden = true
        strip.isHidden = true
        refresh()
    }

    private func closeSettings() {
        guard settingOpen else { return }
        panel?.isHidden = true
        keys.isHidden = false
        strip.isHidden = false
        refresh()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        session.forget()                              // a tail from the last field must not come back here
        closeSettings()
        prefsChanged()
        autoShift()
    }

    override func viewWillLayoutSubviews() {
        keys.showsGlobe = needsInputModeSwitchKey
        let landscape = view.bounds.width > (view.window?.screen.bounds.height ?? view.bounds.height)
        let metrics = KeyboardView.metrics(for: traitCollection, landscape: landscape)
        keys.metrics = metrics
        StripView.height = metrics.strip
        stripContent = metrics.content
        stripHeight?.constant = metrics.strip
        let total = metrics.strip + metrics.height
        if height == nil {
            height = view.heightAnchor.constraint(equalToConstant: total)
            height?.priority = .defaultHigh + 1
            height?.isActive = true
        } else if height?.constant != total {
            height?.constant = total
        }
        super.viewWillLayoutSubviews()
    }

    /// The strip's content height where the system leaves room above the view (Metrics.content).
    private var stripContent: CGFloat = 44

    /// In some fields the system rounds the keyboard's top some 16 points above our view (a
    /// chat's message field), in others the view starts at the very edge (a search field).
    /// With room above, the strip's content sits in the strip's upper part, so that it stands
    /// midway between that edge and the keys; with none, in the strip's middle.
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let above = view.window == nil ? 0 : view.convert(CGPoint.zero, to: nil).y
        let content = above >= 8 ? stripContent : StripView.height
        Trace.log("layout: \(above) above the view, the strip's content \(content) high")
        if StripView.content != content { StripView.content = content }
    }

    override func viewWillDisappear(_ animated: Bool) {
        session.flush()
        super.viewWillDisappear(animated)
    }

    // The host tells us the text or the cursor changed; ours or the person's.
    override func textDidChange(_ textInput: UITextInput?) {
        Trace.log("textDidChange ctx \(Trace.q(textDocumentProxy.documentContextBeforeInput)) word \(Trace.q(session.word)) pending \(Trace.q(session.pending))")
        session.editorChanged()
        refresh()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        Trace.log("selectionDidChange ctx \(Trace.q(textDocumentProxy.documentContextBeforeInput))")
        session.editorChanged()
        refresh()
    }

    // MARK: keys

    private func key(_ key: Key) {
        Trace.log("key \(key)")
        if key != .space { lastSpaceAt = .distantPast }
        switch key {
        case .char(let c):
            kept = []
            let ch = (shifted || capsLock) && c.isLetter ? Character(String(c).uppercased()) : c
            if shifted, !capsLock { setShift(false) }
            type(ch)
        case .space:
            // a second space soon after a word's: a full stop and a space, as iOS's own;
            // while the word's emoji are still offered after its space, it closes the offer
            // and writes nothing
            let now = Date()
            if !kept.isEmpty, !session.holds, session.word.isEmpty, session.pending.isEmpty, lastSpaceAt != .distantPast {
                kept = []                             // the second space in a row puts the kept list away
                lastSpaceAt = .distantPast
            } else if session.holds, case .emoji? = strip.content {
                session.dropHeld()
                lastSpaceAt = .distantPast
            } else if now.timeIntervalSince(lastSpaceAt) < 0.6, stopFits() {
                session.backspace()
                session.insertFinal(". ")
                lastSpaceAt = .distantPast
            } else {
                type(" ")
                lastSpaceAt = now
            }
            keys.symbolsPage = false                  // a sign and a space: the letters back
        case .backspace:
            session.backspace()
        case .shift:
            let now = Date()
            if capsLock { capsLock = false; setShift(false) }
            else if now.timeIntervalSince(lastShiftTap) < 0.3 { capsLock = true; setShift(true) }
            else { setShift(!shifted) }
            lastShiftTap = now
        case .enter:
            kept = []
            session.insertFinal("\n")
            keys.symbolsPage = false
        case .logo:
            break                                     // the key view switched the page
        case .more:
            keys.morePage.toggle()
        case .globe:
            break                                     // the UIButton handles it
        }
        if key != .shift { autoShift() }
        refresh()
    }

    /// The text ends with a word (or a closing sign) and one space: a double space
    /// may make it a full stop.
    private func stopFits() -> Bool {
        session.flush()
        let before = Array(textDocumentProxy.documentContextBeforeInput ?? "")
        guard before.count >= 2, before[before.count - 1] == " " else { return false }
        let c = before[before.count - 2]
        return c.isLetter || c.isNumber || c.unicodeScalars.first.map { (0x300...0x36F).contains($0.value) } == true
            || ")]\"'”’»".contains(c)
    }

    private func type(_ ch: Character) {
        if prefs.enabled { session.type(ch) } else { session.typePlain(ch) }
    }

    private func setShift(_ on: Bool) {
        shifted = on
        keys.shifted = on
        keys.capsLock = capsLock
    }

    /// Shift on at the start of a sentence, where the field asks for it (autoCaps, off by default).
    private func autoShift() {
        guard prefs.autoCaps else { return }
        guard !capsLock, !keys.symbolsPage, session.pending.isEmpty else { return }
        let proxy = textDocumentProxy
        let before = proxy.documentContextBeforeInput ?? ""
        let start: Bool
        switch proxy.autocapitalizationType ?? .sentences {
        case .allCharacters: start = true
        case .words: start = before.isEmpty || before.last?.isWhitespace == true
        case .sentences:
            let t = before.trimmingCharacters(in: .whitespaces)
            start = t.isEmpty || t.hasSuffix("\n") || (before.last == " " && [".", "!", "?"].contains(t.last))
        default: start = false
        }
        if start != shifted { setShift(start) }
    }

    // MARK: the strip

    private func refresh() {
        keys.enabledMode = prefs.enabled
        keys.returnLabel = returnLabel()
        keys.returnSymbol = returnSymbol()
        if settingOpen {
            strip.show(.digits(nil))
            return
        }
        if let sel = textDocumentProxy.selectedText, !sel.isEmpty, session.pending.isEmpty {
            // a word with its emoji or link, selected: the person's own word, to save
            Trace.log("selection \(sel.count) chars own \(OwnWords.parse(sel).map { $0.word + " " + String($0.values.count) } ?? "no"): " + sel.prefix(400).unicodeScalars.map { $0.isASCII && $0.value > 32 ? String($0) : String(format: "<%04X>", $0.value) }.joined())
            if let own = OwnWords.parse(sel) {
                let text = own.word + " → " + own.values.map(OwnWords.label).joined(separator: " ")
                strip.show(.save(text, OwnWords.lookup(typed: own.word, shown: own.word) == own.values))
            } else {
                strip.show(.convert)
            }
            return
        }
        // on the signs the top row is the digits, always: an emoticon typed there (:D) has its
        // emoji once the letters are back
        if keys.symbolsPage {
            strip.show(.digits(nil))
            return
        }
        // inside a word, its suggestions take the digits' place, or wait behind the key at
        // the strip's end for someone who keeps the digits (they write a syllable's tone);
        // after the one space that ended the word they stay (Session.held)
        emoticon = false
        var emoji: [String] = []
        let word = session.holds ? session.heldWord : session.word
        // read from the keys typed since the space: the host's context lags, and may
        // leave out the marked tail (the D of :D)
        if let list = Emoji.emoticons[session.holds ? session.heldRun : session.run] {
            emoticon = true; emoji = list
        } else {
            // the word as typed for Diafon, then as usually spelled (read by the person's own
            // spellings): with conversion on, laza or cool typed as written finds its emoji too
            let spellings = prefs.preferredSources.filter { $0.hasPrefix("stage:") }.map { String($0.dropFirst(6)) }
            // the keyboard has no language of its own and prefers none: every language's hand
            // picks, then the most used
            emoji = Emoji.offer(word, diafon: prefs.enabled, spellings: spellings, languages: Emoji.languages)
            // the person's own word: what they saved for it, first
            let own = OwnWords.lookup(typed: word, shown: session.render(word))
            if !own.isEmpty { emoji = own + emoji.filter { !own.contains($0) } }
        }
        // with no word begun: the list an emoji was picked from, as it was; without one,
        // next to an emoji, that emoji, so a tap repeats it
        if emoji.isEmpty, session.holds { session.dropHeld() }      // nothing to keep open after the space
        if emoji.isEmpty, session.word.isEmpty, session.pending.isEmpty {
            if !kept.isEmpty {
                emoji = kept
            } else {
                var last = Emoji.last(of: textDocumentProxy.documentContextBeforeInput)
                if last == nil, session.run.isEmpty, let p = picked, Date().timeIntervalSince(p.at) < Session.settle { last = p.emoji }
                if let last { emoji = [last] }
            }
        }
        offered = emoji
        Trace.log("strip word \(Trace.q(session.word)) run \(Trace.q(session.run)) pending \(Trace.q(session.pending)) -> \(emoji.prefix(4).joined())")
        strip.show(emoji.isEmpty ? .digits(nil) : prefs.stripDigits ? .digits(emoji[0]) : .emoji(emoji))
    }

    /// An emoji from the strip takes the place of the word or the emoticon it came from.
    private func pickEmoji(_ e: String) {
        Trace.log("pick \(e) word \(Trace.q(session.word)) ctx \(Trace.q(textDocumentProxy.documentContextBeforeInput))")
        kept = offered
        picked = (e, Date())
        lastSpaceAt = .distantPast
        if session.holds {
            session.pickHeld(e, emoticon: emoticon)
        } else if emoticon {
            session.replaceRun(with: e)
        } else {
            session.pick(e)
        }
        keys.symbolsPage = false
        autoShift()
        refresh()
    }

    private func returnSymbol() -> String {
        switch textDocumentProxy.returnKeyType ?? .default {
        case .send: return "arrow.up"
        case .google, .yahoo, .search: return "magnifyingglass"
        case .go, .next, .continue, .route, .join: return "arrow.right"
        case .done: return "checkmark"
        default: return "return.left"
        }
    }

    private func returnLabel() -> String {
        switch textDocumentProxy.returnKeyType ?? .default {
        case .go: return "go"
        case .google, .yahoo, .search: return "search"
        case .join: return "join"
        case .next: return "next"
        case .route: return "route"
        case .send: return "send"
        case .done: return "done"
        case .continue: return "continue"
        case .emergencyCall: return "call"
        default: return "return"
        }
    }

    /// The selection, in a language's spelling, read from the source detected (the
    /// person's own languages preferred) and written in Diafon, the one target.
    private func convertSelection() {
        guard let text = textDocumentProxy.selectedText, !text.isEmpty else { return }
        let source = Diafon.shared.sourceFor(text, target: "script", prefer: prefs.preferredSources)
        textDocumentProxy.insertText(Diafon.shared.convert(text, source, "script", tones: prefs.tones, join: prefs.join))
        refresh()
    }

    private func prefsChanged() {
        session.flush()                              // the shown tail belongs to the old renderer
        session.render = prefs.renderer()
        session.mode = prefs.tailMode
        keys.operatorKeys = Diafon.shared.operators
        Diafon.shared.unusedKeys(drop: !prefs.plainUnused)
        refresh()
    }
}
