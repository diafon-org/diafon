// The input controller: keystrokes in, converted text out, by the streaming
// rule. The state is `pending`, the typed tail whose reading can still
// change. The tail is written into the app as ordinary text and rewritten
// in place when a key changes it (sy: s, then ș over it), so the app has
// every letter the moment it is typed: its autocompletion, search fields and
// spell check see the word as it grows. An app that cannot say what is
// before the caret gets the tail as underlined marked text instead, as does
// everyone with `defaults write org.diafon.inputmethod.Diafon underline -bool true`.
import Carbon
import Cocoa
import InputMethodKit

@objc(DiafonInputController)
public class DiafonInputController: IMKInputController {
    private var pending = ""                 // the typed tail still composing, as typed
    private var shown = ""                   // the tail as it stands in the app's text, before the caret; "" while it is marked text
    private var direct = true                // this tail is written as ordinary text (decided where a tail starts)
    /// The tail as it stood before each of the last rewrites, and where it ended: an app that
    /// answers from a copy of its text (Chromium, so every Electron app) still shows one of
    /// these for a moment after a rewrite. `caret` is where the tail ends now, by our own count.
    private var earlier: [(caret: Int, shown: String)] = []
    private var caret = 0
    private var editedAt = Date.distantPast
    private static let lag: TimeInterval = 1
    /// The word being typed, for its emoji (EmojiBar, when turned on): its keys since the
    /// space, and what of it stands in the text before the tail. `quiet`: Esc hid the bar
    /// for this word.
    private var wordKeys = ""
    private var wordHead = ""
    private var quiet = false
    private var wordRect: NSRect?            // where the bar stands for this word
    private var wordAsked = false            // the app was asked where this word is
    /// The list an emoji was picked from stays up as it was, to pick from again and again
    /// (🤷😅🤷): through one space, until two in a row, or anything else typed.
    private var kept = false, keptSpace = false
    /// Where each app said its last word was, and at which character: an app that names the
    /// same place for a word somewhere else (VS Code: a caret of long ago, wherever the text
    /// is) is not believed, and the bar goes to the bottom of the screen.
    private static var lastPlace: [String: (at: Int, rect: NSRect)] = [:]
    /// Apps that take the tail as marked text: they cannot give back the text before the caret.
    private static var markedOnly: Set<String> = ["com.apple.Terminal", "com.googlecode.iterm2"]
    private let anyRange = NSRange(location: NSNotFound, length: NSNotFound)
    private var prefs: Prefs { Prefs.shared }

    private var output: String { prefs.output }
    private func render() -> (String) -> String { prefs.renderer(output) }

    // MARK: the input mode (tools/modes.py)

    /// The system tells that the mode was picked (the input menu, the Globe key, Control-Space):
    /// org.diafon.inputmethod.Diafon.universal.
    public override func setValue(_ value: Any!, forTag tag: Int, client sender: Any!) {
        guard tag == Int(kTextServiceInputModePropertyTag), let id = value as? String, let out = Keyboards.output(id) else {
            super.setValue(value, forTag: tag, client: sender)
            return
        }
        use(out, sender)
    }

    /// Write in a keyboard's output from here on. The tail typed so far belongs to the
    /// output before, and is made final in it first. A keyboard always converts: the
    /// plain keys are another keyboard.
    private func use(_ out: String, _ sender: Any!) {
        if !prefs.enabled { prefs.enabled = true }
        guard out != prefs.output else { return }
        if let client = sender as? IMKTextInput { flush(client) }
        prefs.output = out
    }

    /// A field is entered. The keyboard selected in the system says what is written,
    /// whether or not the system sends the mode with the switch (a keyboard kept per document).
    public override func activateServer(_ sender: Any!) {
        pending = ""
        shown = ""
        endWord()
        if EmojiBar.on { DispatchQueue.global(qos: .utility).async { _ = Emoji.languages } }     // the table is read ahead of the first word
        if let out = Keyboards.current { use(out, sender) }
        if let client = sender as? IMKTextInput { applyLayout(client) }
    }

    /// The layout under Diafon: plain letters and digits, placed as the person's own keyboard places them.
    private func applyLayout(_ client: IMKTextInput) {
        client.overrideKeyboard(withKeyboardNamed: Keyboards.baseLayout)
    }

    public override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.rawValue)
    }

    public override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, let client = sender as? IMKTextInput else { return false }

        guard event.type == .keyDown else { return false }
        if !prefs.enabled { return false }                     // a plain keyboard: touch nothing

        // the emoji bar: the down or the right arrow steps in; inside, left and right move,
        // Return or the space picks, Esc and the up and down arrows step out. Outside it the
        // up arrow or Esc puts the bar away for this word and does nothing else (the app's
        // own list under the caret stays, and so does the text). Any other key leaves it
        // and is typed as ever
        let bar = EmojiBar.shared
        if bar.shows(for: self), event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
            if bar.active {
                switch event.keyCode {
                case 123: bar.move(-1); return true
                case 124: bar.move(1); return true
                case 125, 126, 53: bar.stepOut(); return true
                case 36, 76, 49:
                    if let e = bar.chosen { pick(e, client) }
                    return true
                default: bar.stepOut()
                }
            } else if event.keyCode == 125 || event.keyCode == 124 {
                bar.stepIn(); return true
            } else if event.keyCode == 126 || event.keyCode == 53 {
                if kept { endWord() } else { quiet = true; bar.hide() }
                return true
            }
        }

        // shortcuts and navigation: make the tail final, let the app have the key
        if !event.modifierFlags.intersection([.command, .control, .option]).isEmpty { flush(client); return false }
        switch event.keyCode {
        case 51:                                               // backspace edits the tail first
            keptSpace = false
            if pending.isEmpty { return false }
            if !direct { pending.removeLast(); mark(client); return true }
            // a tail of one key is one plain letter: the app deletes it itself
            guard pending.count > 1, let caret = tailEnd(client) else { pending = ""; shown = ""; endWord(); return false }
            pending.removeLast()
            rewrite(client, caret, render()(pending))
            if !wordKeys.isEmpty { wordKeys.removeLast() }
            suggest(client)
            return true
        case 53:                                               // escape: the tail goes in as typed
            if pending.isEmpty { return false }
            if !direct { insert(client, pending); pending = ""; mark(client); return true }
            if let caret = tailEnd(client) { rewrite(client, caret, pending) }
            pending = ""; shown = ""; endWord()
            return true
        case 36, 76, 48, 123, 124, 125, 126:                   // return, enter, tab, arrows
            flush(client); return false
        default: break
        }
        guard let chars = event.characters, !chars.isEmpty else { return false }
        if kept, pending.isEmpty, chars == " " {               // the kept list: one space is typed, the second puts the list away
            if keptSpace { endWord(); return true }
            keptSpace = true
            flushKeeping(client, " ")
            return true
        }
        for ch in chars {
            if ch.isLetter || ch.isNumber || ch == " " || ch.isPunctuation || ch.isSymbol { type(client, ch) }
            else { flush(client); return false }
        }
        return true
    }

    /// One character in: the streaming rule decides what is final.
    private func type(_ client: IMKTextInput, _ ch: Character) {
        if pending.isEmpty { direct = writesDirect(client) }
        trace("key \(Self.q(String(ch)))", client)
        guard direct else {
            let (committed, tail) = prefs.stream(pending + String(ch))
            if !committed.isEmpty { insert(client, committed) }
            pending = tail
            mark(client)
            return
        }
        var caret = 0
        if !pending.isEmpty {
            if let c = tailEnd(client) { caret = c } else { trace("tail lost before \(ch)", client); pending = ""; shown = ""; endWord() }      // the caret has moved: what was typed is final
        }
        if pending.isEmpty {                                   // a new tail starts where the caret (or the selection it replaces) is
            let sel = client.selectedRange()
            caret = sel.location == NSNotFound ? 0 : sel.location
            earlier = []
        }
        let (committed, tail) = prefs.stream(pending + String(ch))
        pending = tail
        rewrite(client, caret, committed + (tail.isEmpty ? "" : render()(tail)))
        shown = tail.isEmpty ? "" : render()(tail)
        // the word, for its emoji: letters, and the digits after them (tones)
        if ch.isLetter || (ch.isNumber && !wordKeys.isEmpty) {
            if kept { kept = false; keptSpace = false; wordRect = nil; wordAsked = false }      // a new word, a new list in its own place
            wordKeys.append(ch); wordHead += committed
            suggest(client)
        } else if ch == " ", tail.isEmpty, !wordKeys.isEmpty, EmojiBar.shared.shows(for: self) {
            // the one space after the word: its list stays, and an emoji picked now goes
            // in after the space, the word kept; a second space puts the list away
            wordKeys = ""; wordHead = ""; kept = true; keptSpace = true
        } else { endWord() }
    }

    // MARK: the word's emoji (EmojiBar), when turned on in the menu

    /// A space typed while the list is kept: written as it is, the list stays.
    private func flushKeeping(_ client: IMKTextInput, _ text: String) {
        trace("key \(Self.q(text)), the list kept", client)
        client.insertText(text, replacementRange: anyRange)
    }

    private func endWord() {
        wordKeys = ""; wordHead = ""; quiet = false; wordRect = nil; wordAsked = false
        kept = false; keptSpace = false
        if EmojiBar.shared.owner === self { EmojiBar.shared.hide() }
    }

    /// The bar under the word being typed, with the emoji it names: as typed for Diafon,
    /// then as usually spelled. The keyboard prefers no language.
    private func suggest(_ client: IMKTextInput) {
        guard EmojiBar.on, direct, !quiet, !wordKeys.isEmpty else {
            if EmojiBar.shared.owner === self { EmojiBar.shared.hide() }
            return
        }
        let p = prefs
        let own = Emoji.languages
        let spellings = p.preferredSources.filter { $0.hasPrefix("stage:") }.map { String($0.dropFirst(6)) }
        let list = Emoji.offer(wordKeys, diafon: true, spellings: spellings, languages: own, limit: EmojiBar.most)
        // where the word starts on the screen; an app that does not say gets the bar at the bottom
        // asked once per word, at the caret as the app itself reports it, and kept: the bar
        // stays put while the word grows, and an app that answers for the caret alone
        // (Chromium gives its window's corner for any other place) is asked nothing else
        if !wordAsked {
            wordAsked = true
            var rect = NSRect.zero
            let sel = client.selectedRange()
            let at = sel.location == NSNotFound ? 0 : sel.location
            client.attributes(forCharacterIndex: at, lineHeightRectangle: &rect)
            let id = client.bundleIdentifier() ?? ""
            let stale = Self.lastPlace[id].map { $0.rect == rect && $0.at != at } ?? false
            Self.lastPlace[id] = (at, rect)
            if rect.height > 0, !(rect.origin.x == 0 && rect.origin.y == 0), !stale { wordRect = rect }
            trace("emoji bar at \(rect)\(stale ? ", the same as for the last word: not believed" : "")", client)
        }
        EmojiBar.shared.show(list, under: wordRect, owner: self) { [weak self] e in
            guard let self, let client = self.client() else { return }
            self.pick(e, client)
        }
    }

    /// The emoji takes the word's place, where the word still stands before the caret as it
    /// was written; otherwise it goes in at the caret and nothing is removed.
    private func pick(_ emoji: String, _ client: IMKTextInput) {
        let word = wordHead + shown, n = (word as NSString).length
        let sel = client.selectedRange()
        var range = anyRange
        if n > 0, sel.location != NSNotFound, sel.length == 0, sel.location >= n,
           client.attributedSubstring(from: NSRange(location: sel.location - n, length: n))?.string == word {
            range = NSRange(location: sel.location - n, length: n)
        }
        trace("emoji \(emoji) over \(Self.q(word)): \(range.location == NSNotFound ? "at the caret" : "in its place")", client)
        client.insertText(emoji, replacementRange: range)
        pending = ""; shown = ""; earlier = []
        // the list stays where it is, as it is, for the next pick
        wordKeys = ""; wordHead = ""; kept = true; keptSpace = false
    }

    // MARK: the tail as ordinary text

    /// Whether a new tail is written as ordinary text: unless it is turned off, or the app
    /// is known not to give back its text, or it does not say where the caret is.
    private func writesDirect(_ client: IMKTextInput) -> Bool {
        if UserDefaults.standard.bool(forKey: "underline") { return false }
        if let id = client.bundleIdentifier(), Self.markedOnly.contains(id) { return false }
        return client.selectedRange().location != NSNotFound
    }

    /// Where the tail ends, if it still stands right before the caret as it was written; nil if
    /// the caret has moved or the text has changed. An app that gives no text back is remembered.
    private func tailEnd(_ client: IMKTextInput) -> Int? {
        let n = (shown as NSString).length
        let sel = client.selectedRange()
        guard n > 0, sel.location != NSNotFound, sel.length == 0, sel.location >= n else { return nil }
        guard let got = client.attributedSubstring(from: NSRange(location: sel.location - n, length: n))?.string else {
            if let id = client.bundleIdentifier() { Self.markedOnly.insert(id) }
            return nil
        }
        if got == shown { return sel.location }
        // The app may be behind: Chromium answers from a copy of its text that a rewrite does
        // not touch until the page reports back, so a key typed right after one (the second y
        // of tyy) finds the tail as it was. Then the tail is where we put it.
        guard Date().timeIntervalSince(editedAt) < Self.lag else { return nil }
        for old in earlier where !old.shown.isEmpty && sel.location == old.caret {
            let m = (old.shown as NSString).length
            if old.caret >= m, client.attributedSubstring(from: NSRange(location: old.caret - m, length: m))?.string == old.shown {
                trace("app behind: shows \(Self.q(old.shown)) for \(Self.q(shown))", client)
                return caret
            }
        }
        return nil
    }

    // MARK: a trace of the edits, for a report: defaults write org.diafon.inputmethod.Diafon trace -bool true
    // (~/Library/Caches/DiafonIM-trace.log, the last 400 lines; it holds what was typed, so it is off unless asked for)

    private static var lines: [String] = []
    private static let traceURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("DiafonIM-trace.log")
    private static let traceFormat: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f }()
    private static func q(_ t: String?) -> String {
        guard let t else { return "nil" }
        return "\"" + t.unicodeScalars.map { $0.isASCII && $0.value >= 32 ? String($0) : String(format: "<%04X>", $0.value) }.joined() + "\""
    }
    private func trace(_ what: @autoclosure () -> String, _ client: IMKTextInput) {
        guard UserDefaults.standard.bool(forKey: "trace") else { return }
        let sel = client.selectedRange()
        var before: String? = nil
        if sel.location != NSNotFound, sel.location > 0 {
            let n = min(sel.location, 8)
            before = client.attributedSubstring(from: NSRange(location: sel.location - n, length: n))?.string
        }
        Self.lines.append("\(Self.traceFormat.string(from: Date())) \(client.bundleIdentifier() ?? "?") \(direct ? "direct" : "marked") pending \(Self.q(pending)) shown \(Self.q(shown)) sel \(sel.location == NSNotFound ? "none" : "\(sel.location)+\(sel.length)") before \(Self.q(before)): \(what())")
        if Self.lines.count > 400 { Self.lines.removeFirst(Self.lines.count - 400) }
        if let url = Self.traceURL { try? Self.lines.joined(separator: "\n").write(to: url, atomically: false, encoding: .utf8) }
    }

    /// The tail standing before the caret becomes `text`: only what differs is touched, by
    /// whole letters, so a letter that only follows the tail is a plain insertion.
    private func rewrite(_ client: IMKTextInput, _ caret: Int, _ text: String) {
        var keep = zip(shown, text).prefix { $0 == $1 }.count
        // a tail that only gets shorter (sz, then s over it) would insert nothing, and apps
        // drop an empty insertion with its range: the letter before goes in again with it
        if keep > 0, keep == text.count, keep < shown.count { keep -= 1 }
        let gone = (String(shown.dropFirst(keep)) as NSString).length
        let new = String(text.dropFirst(keep))
        trace("rewrite to \(Self.q(text)): \(gone) back, \(Self.q(new)) in", client)
        earlier.append((caret, shown))
        if earlier.count > 4 { earlier.removeFirst() }
        self.caret = caret - gone + (new as NSString).length
        editedAt = Date()
        if gone == 0 {
            if !new.isEmpty { client.insertText(new, replacementRange: anyRange) }
        } else {
            client.insertText(new, replacementRange: NSRange(location: caret - gone, length: gone))
        }
        shown = text
    }

    /// Final text replaces whatever is marked; the mark is redrawn after.
    private func insert(_ client: IMKTextInput, _ text: String) {
        client.insertText(text, replacementRange: anyRange)
    }

    private func mark(_ client: IMKTextInput) {
        let shown = pending.isEmpty ? "" : render()(pending)
        let attrs: [NSAttributedString.Key: Any] = [.underlineStyle: NSUnderlineStyle.single.rawValue]
        client.setMarkedText(NSAttributedString(string: shown, attributes: attrs),
                             selectionRange: NSRange(location: (shown as NSString).length, length: 0),
                             replacementRange: anyRange)
    }

    /// Make the composing tail final as it stands.
    private func flush(_ client: IMKTextInput) {
        endWord()
        guard !pending.isEmpty else { return }
        if direct { pending = ""; shown = ""; return }       // it stands in the text already, as it would be made final
        insert(client, render()(pending))
        pending = ""
        mark(client)
    }

    public override func commitComposition(_ sender: Any!) {
        if let client = sender as? IMKTextInput { flush(client) }
    }

    public override func deactivateServer(_ sender: Any!) {
        if let client = sender as? IMKTextInput { flush(client) }
    }

    // MARK: the status menu, under the input source in the menu bar

    public override func menu() -> NSMenu! {
        // Shown by a system process, which sends back only top-level clicks (a
        // submenu's never arrive) and greys every item unless enabling is by
        // hand. So: flat and short, and only the conversions. Where the letters sit
        // follows the Mac's own keyboard layout.
        let m = NSMenu()
        m.autoenablesItems = false
        // the selection in the app, converted in place: from the source detected, or chosen, always to Diafon
        // (a language's spelling is never a target: Diafon does not hold what it would need)
        let conv = NSMenuItem(title: "Convert selection to Diafon", action: #selector(convertSelection(_:)), keyEquivalent: "")
        m.addItem(conv)
        m.addItem(NSMenuItem(title: "Convert selection…", action: #selector(convertSelectionChoosing(_:)), keyEquivalent: ""))
        // the one thing set here: a word's emoji in a bar under it (EmojiBar), off unless asked for
        m.addItem(.separator())
        let emoji = NSMenuItem(title: "Emoji suggestions", action: #selector(toggleEmoji(_:)), keyEquivalent: "")
        emoji.state = EmojiBar.on ? .on : .off
        m.addItem(emoji)
        return m
    }

    @objc func toggleEmoji(_ sender: Any!) {
        EmojiBar.on.toggle()
        if !EmojiBar.on { EmojiBar.shared.hide() }
    }

    /// The app's selection, through the input-method connection.
    private func selection() -> (IMKTextInput, NSRange, String)? {
        guard let client = self.client() else { return nil }
        let range = client.selectedRange()
        guard range.location != NSNotFound, range.length > 0,
              let text = client.attributedSubstring(from: range)?.string, !text.isEmpty else {
            Hud.shared.show("Select some text first", near: nil)
            return nil
        }
        return (client, range, text)
    }

    @objc func convertSelection(_ sender: Any!) {
        guard let (client, range, text) = selection() else { return }
        let p = prefs
        let source = Diafon.shared.sourceFor(text, target: "script", prefer: p.preferredSources)
        client.insertText(Diafon.shared.convert(text, source, "script", tones: p.tones, join: p.join), replacementRange: range)
    }

    @objc func convertSelectionChoosing(_ sender: Any!) {
        guard let (client, range, text) = selection() else { return }
        if let result = ConvertWindow.run(text) { client.insertText(result, replacementRange: range) }
    }

}
