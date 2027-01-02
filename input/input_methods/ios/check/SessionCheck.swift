// The keyboard's keystroke logic against a simulated editor, driven by
// tests/test_ios_session.py: Session (input_methods/ios/Shared) over a string
// editor that behaves as UITextInput does (insertText replaces marked text,
// deleteBackward takes one grapheme). Prints "session holds N checks", or
// each failure and exits 1.
//
//   stream    every stream trace of the typing (spec/diafon-v2.json), in both tail modes: after each key
//             the editor shows the trace's committed text so far plus the
//             render of its pending tail, and the session's tail is the trace's
//   fuzz      seeded random keys and backspaces in every output and both
//             modes, against a model of what the editor should show
//   cases     flush, take, editorChanged (orphaned and kept tails)
import Foundation

final class StringEditor: TextSink {
    var text = ""                      // final text before the cursor
    var marked = ""                    // marked text at the cursor
    var display: String { text + marked }
    func insertText(_ t: String) { marked = ""; text += t }
    func deleteBackward() { if !marked.isEmpty { marked.removeLast() } else if !text.isEmpty { text.removeLast() } }
    func setMarkedText(_ t: String) { marked = t }
    func unmarkText() { text += marked; marked = "" }
    var contextBefore: String? { display }
}

/// A small seeded generator, so a failure replays.
struct Rng { var s: UInt64; mutating func next(_ n: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) % UInt64(n)) } }

let D = Diafon.shared
/// A session writing an output, as the keyboard makes it (Prefs.renderer, Prefs.stream).
func session(_ ed: TextSink, _ mode: TailMode, _ out: String = "script") -> Session {
    Session(sink: ed, mode: mode, render: { D.render($0, output: out) },
            stream: { D.stream($0, output: out) })
}

@main
enum SessionCheck {
    static var checks = 0, failures: [String] = []
    static func expect(_ ok: Bool, _ what: @autoclosure () -> String) {
        checks += 1
        if !ok { failures.append(what()) }
    }

    static func main() {
        Session.settle = 0                          // the logic first; the window is checked on its own below
        let path = CommandLine.arguments[1]
        let spec = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any]
        let traces = (spec["vectors"] as! [String: Any])["stream"] as! [String: [[String]]]
        let modes: [TailMode] = [.marked, .replace]

        // stream: the spec traces, key by key
        for (text, trace) in traces.sorted(by: { $0.key < $1.key }) {
            for mode in modes {
                let ed = StringEditor(), s = session(ed, mode)
                var head = ""
                for (ch, step) in zip(text, trace) {
                    s.type(ch)
                    head += step[1]
                    let want = head + (step[2].isEmpty ? "" : D.render(step[2]))
                    expect(ed.display == want && s.pending == step[2],
                           "stream \(mode) \(text.debugDescription) at \(String(ch).debugDescription): shows \(ed.display.debugDescription), want \(want.debugDescription); pending \(s.pending.debugDescription), want \(step[2].debugDescription)")
                }
                s.flush()
                expect(ed.marked.isEmpty && ed.text == head + (trace.last![2].isEmpty ? "" : D.render(trace.last![2])),
                       "stream \(mode) \(text.debugDescription): after flush \(ed.text.debugDescription) marked \(ed.marked.debugDescription)")
            }
        }

        // the person's own words: a selection parsed, saved, found as typed, as shown and without accents
        do {
            var store: [String: [String]] = [:]
            OwnWords.read = { store }; OwnWords.write = { store = $0 }
            expect(OwnWords.parse("ezvan 🤷")?.values == ["🤷"] && OwnWords.parse("Ezvan 🤷")?.word == "ezvan", "own: ezvan 🤷")
            expect(OwnWords.parse("ezvan 🤷😅 👍")?.values == ["🤷", "😅", "👍"], "own: several emoji \(String(describing: OwnWords.parse("ezvan 🤷😅 👍")))")
            expect(OwnWords.parse("nice https://media.giphy.com/media/abc/giphy.gif")?.values == ["https://media.giphy.com/media/abc/giphy.gif"], "own: a link")
            expect(OwnWords.parse("nemjo https://media.giphy.com/media/v1  Y2lkPTc5/gvnBUe6e3ZRxC/giphy.gif")?.values == ["https://media.giphy.com/media/v1.Y2lkPTc5/gvnBUe6e3ZRxC/giphy.gif"], "own: the full stop iOS turns into two spaces")
            expect(OwnWords.parse("two  words") == nil && OwnWords.parse("ezvan  🤷")?.values == ["🤷"], "own: two spaces elsewhere")
            expect(OwnWords.parse("two words") == nil && OwnWords.parse("ezvan") == nil && OwnWords.parse("🤷 ezvan") == nil && OwnWords.parse("a b 🤷") == nil, "own: not a word and its values")
            expect(OwnWords.lookup(typed: "ezvan", shown: "ezvan").isEmpty, "own: nothing saved yet")
            OwnWords.save("ezvan", ["🤷"])
            OwnWords.save("szív", ["💚"])
            OwnWords.save("kuța", ["🐕‍🦺"])
            expect(OwnWords.lookup(typed: "ezvan", shown: D.render("ezvan")) == ["🤷"], "own: ezvan as typed")
            expect(OwnWords.lookup(typed: "Ezvan", shown: D.render("Ezvan")) == ["🤷"], "own: any case")
            expect(OwnWords.lookup(typed: "sziv", shown: D.render("sziv")) == ["💚"], "own: szív typed without its accent")
            expect(OwnWords.lookup(typed: "kutya", shown: D.render("kutya")) == ["🐕‍🦺"], "own: a Diafon word by its keys (kutya: \(D.render("kutya")))")
            expect(OwnWords.lookup(typed: "ezva", shown: "ezva").isEmpty, "own: a word merely begun finds nothing")
            expect(OwnWords.label("https://media.giphy.com/media/abc/giphy.gif") == "GIF" && OwnWords.label("https://www.example.org/a") == "example.org" && OwnWords.label("🤷") == "🤷", "own: labels")
            OwnWords.remove("ezvan")
            expect(OwnWords.lookup(typed: "ezvan", shown: "ezvan").isEmpty && OwnWords.all.count == 2, "own: removed")
        }

        // fuzz: random keys, written out and left as keys, both modes, against a model
        let outputs = ["script", "transport"]
        let keys = Array("synzwaeouiqtkcxlrhy1234 ,.;'SYN") + ["⌫", "⌫"]
        var rng = Rng(s: 0x5eed)
        for out in outputs {
            let render: (String) -> String = { D.render($0, output: out) }
            for mode in modes {
                for run in 0..<40 {
                    let ed = StringEditor(), s = session(ed, mode, out)
                    var final = "", pending = "", typed = ""
                    for _ in 0..<(8 + rng.next(24)) {
                        let k = keys[rng.next(keys.count)]
                        typed.append(k)
                        if k == "⌫" {
                            s.backspace()
                            if !pending.isEmpty { pending.removeLast() } else if !final.isEmpty { final.removeLast() }
                        } else {
                            s.type(k)
                            let (h, t) = D.stream(pending + String(k), output: out)
                            final += h; pending = t
                        }
                        let want = final + (pending.isEmpty ? "" : render(pending))
                        if ed.display != want || s.pending != pending {
                            expect(false, "fuzz \(out) \(mode) run \(run) keys \(typed.debugDescription): shows \(ed.display.debugDescription), want \(want.debugDescription)")
                            break
                        }
                    }
                    checks += 1
                }
            }
        }

        // cases
        for mode in modes {
            do {   // insertFinal settles the tail first
                let ed = StringEditor(), s = session(ed, mode)
                for c in "sy" { s.type(c) }
                s.insertFinal("\n")
                expect(ed.display == "ș\n" && ed.marked.isEmpty, "insertFinal \(mode): \(ed.display.debugDescription)")
            }
            do {   // backspace through the tail and on into final text, a whole grapheme at a time
                let ed = StringEditor(), s = session(ed, mode)
                for c in "nyany" { s.type(c) }
                expect(ed.display == "n̦an̦", "backspace \(mode) setup: \(ed.display.debugDescription)")
                s.backspace(); s.backspace()
                expect(ed.display == "n̦a" && s.pending.isEmpty, "backspace \(mode) tail: \(ed.display.debugDescription)")
                s.backspace(); s.backspace()
                expect(ed.display == "", "backspace \(mode) final: \(ed.display.debugDescription)")
            }
        }
        for mode in modes {
            do {   // a tail still before the cursor stays the session's
                let ed = StringEditor(), s = session(ed, mode)
                for c in "ny" { s.type(c) }
                s.editorChanged()
                s.type("a")
                expect(ed.display == "n̦a", "kept tail \(mode): \(ed.display.debugDescription)")
            }
            do {   // the cursor moved away: the tail is orphaned and stays final, unmarked
                let ed = StringEditor(), s = session(ed, mode)
                for c in "ny" { s.type(c) }
                ed.unmarkText(); ed.text += " x"    // the person tapped elsewhere and typed
                s.editorChanged()
                s.type("e"); s.type("q")
                expect(ed.display == "n̦ x" + D.render("eq") && s.pending == "eq",
                       "orphaned tail \(mode): \(ed.display.debugDescription)")
            }
        }
        for mode in modes {   // emoji: the word typed is tracked, and a picked emoji takes its place
            let ed = StringEditor(), s = session(ed, mode)
            for c in "ok haqrt" { s.type(c) }
            expect(s.word == "haqrt", "word \(mode): \(s.word.debugDescription)")
            s.backspace()
            expect(s.word == "haqr", "word after backspace \(mode): \(s.word.debugDescription)")
            s.type("t")
            s.pick("❤️")
            expect(ed.display == "ok ❤️" && ed.marked.isEmpty && s.pending.isEmpty && s.word.isEmpty,
                   "pick \(mode): \(ed.display.debugDescription)")
            s.type(" "); for c in "syok" { s.type(c) }
            expect(s.word == "syok", "word after space \(mode): \(s.word.debugDescription)")
            ed.unmarkText(); ed.text += " x"                // the person moved and typed: the word is not ours
            s.editorChanged()
            expect(s.word.isEmpty, "word dropped on an outside edit \(mode): \(s.word.debugDescription)")
            s.pick("🔥")                                       // no word: the emoji goes in, nothing is deleted
            expect(ed.display.hasSuffix(" x🔥"), "pick with no word \(mode): \(ed.display.debugDescription)")
        }
        for mode in modes {   // after the one space that ended a word its emoji stay offered: a pick goes in after the space, the word stays
            let ed = StringEditor(), s = session(ed, mode)
            for c in "ok haqrt " { s.type(c) }
            expect(s.holds && s.heldWord == "haqrt" && s.word.isEmpty, "held after a space \(mode): \(s.heldWord.debugDescription)")
            let word = ed.display
            s.pickHeld("❤️", emoticon: false)
            expect(word.hasSuffix(" ") && word.count > 4 && ed.display == word + "❤️" && !s.holds, "pick after the space \(mode): \(ed.display.debugDescription)")
            for c in " haqrt " { s.type(c) }
            let again = ed.display
            s.dropHeld()                                     // the second space: the offer is closed, nothing written
            expect(ed.display == again && again.hasPrefix(word + "❤️ ") && !s.holds, "closed offer \(mode): \(ed.display.debugDescription)")
            for c in "ok " { s.type(c) }
            s.type("a")
            expect(!s.holds, "the next key lets the held word go \(mode)")
            s.type(" "); s.backspace()
            expect(!s.holds, "a backspace lets the held word go \(mode)")
            for c in " :D " { s.type(c) }
            expect(s.heldRun == ":D", "held emoticon \(mode): \(s.heldRun.debugDescription)")
            s.pickHeld("😃", emoticon: true)
            expect(ed.display.hasSuffix("a 😃 "), "emoticon picked after the space \(mode): \(ed.display.debugDescription)")
            for c in "haqrt " { s.type(c) }
            ed.unmarkText(); ed.text += "x"                 // an edit from outside: the held word is not ours
            s.editorChanged()
            expect(!s.holds, "held word dropped on an outside edit \(mode)")
        }
        for mode in modes {   // a number before a word is not the word's: a picked emoji leaves it
            let ed = StringEditor(), s = session(ed, mode)
            for c in "ok 5kutya" { s.type(c) }
            expect(s.word == "kutya", "word after a digit \(mode): \(s.word.debugDescription)")
            s.pick("🐶")
            expect(ed.display == "ok 5🐶", "pick after a digit \(mode): \(ed.display.debugDescription)")
            for c in " ni3" { s.type(c) }
            expect(s.word == "ni3", "a tone digit stays the word's \(mode): \(s.word.debugDescription)")
            let plain = StringEditor(), p = session(plain, mode)
            for c in "b4 kutya2" { p.typePlain(c) }
            expect(p.word.isEmpty, "conversion off, a digit ends the word \(mode): \(p.word.debugDescription)")
        }
        for mode in modes {   // the field cleared under the tail (a search field's ✕): flush writes nothing back
            let ed = StringEditor(), s = session(ed, mode)
            for c in "ok ny" { s.type(c) }
            ed.text = ""; ed.marked = ""
            s.flush()
            expect(ed.display.isEmpty && s.pending.isEmpty, "cleared field, flush \(mode): \(ed.display.debugDescription)")
            for c in "ny" { s.type(c) }
            s.forget()
            expect(s.pending.isEmpty && s.word.isEmpty, "forget \(mode)")
        }
        do {   // a lagging context right after our own edit does not orphan the tail
            Session.settle = 10
            let ed = StringEditor(), s = session(ed, .marked)
            for c in "ny" { s.type(c) }
            ed.marked = ""                                  // the host has not caught up
            s.editorChanged()
            expect(s.pending == "ny", "settle window keeps the tail")
            Session.settle = 0
        }
        do {   // conversion off: the word is still tracked, and a picked emoji replaces it as typed
            let ed = StringEditor(), s = session(ed, .marked)
            for c in "ok kutya" { s.typePlain(c) }
            expect(s.word == "kutya" && ed.display == "ok kutya", "plain word: \(s.word.debugDescription)")
            s.backspace(); s.typePlain("a")
            expect(s.word == "kutya", "plain word after backspace: \(s.word.debugDescription)")
            s.pick("🐶")
            expect(ed.display == "ok 🐶", "plain pick: \(ed.display.debugDescription)")
            let mine = ["hu", "en", "cs"]
            expect(Emoji.plain("kutya", spellings: mine).first == "🐶", "plain kutya: \(Emoji.plain("kutya", spellings: mine))")
            expect(Emoji.plain("sziv", spellings: mine).first == "❤️", "plain sziv: \(Emoji.plain("sziv", spellings: mine))")
            expect(Emoji.plain("napszem", spellings: mine).contains("😎"), "plain napszem: \(Emoji.plain("napszem", spellings: mine))")
            expect(Emoji.plain("kutya", spellings: mine).prefix(2) == ["🐶", "🐕"], "plain kutya, read in full first: \(Emoji.plain("kutya", spellings: mine))")
            // ly is l̦: the word is found as spelled, as typed with l̦ and as typed with j
            expect(Emoji.plain("hely", spellings: mine).contains("📍"), "plain hely: \(Emoji.plain("hely", spellings: mine))")
            expect(Emoji.choices("hel̦", languages: mine).contains("📍"), "hel̦: \(Emoji.choices("hel̦", languages: mine))")
            expect(Emoji.choices("hej", languages: mine).contains("📍"), "hej: \(Emoji.choices("hej", languages: mine))")
            expect(Emoji.plain("napszemuveg", spellings: mine).contains("😎"), "plain napszemuveg (u for ü): \(Emoji.plain("napszemuveg", spellings: mine))")
            // no language preferred (the Diafon keyboard): every language's hand picks lead
            expect(Emoji.choices("boc̣", languages: Emoji.languages).first == "🙏" && Emoji.choices("u̦at", languages: Emoji.languages).first == "🤔",
                   "none preferred: \(Emoji.choices("boc̣", languages: Emoji.languages)) \(Emoji.choices("u̦at", languages: Emoji.languages))")
            do {   // sir: as typed for Diafon 🫡 leads; the Hungarian 😭 stands before the English word's others only with none preferred
                let none = Emoji.plain("sir", spellings: ["en"], languages: Emoji.languages), en = Emoji.plain("sir", spellings: ["en"], languages: ["en"])
                expect(none.prefix(2) == ["🫡", "😭"] && en.first == "🫡" && (en.firstIndex(of: "💁") ?? 99) < (en.firstIndex(of: "😭") ?? 0), "plain sir, none preferred and English: \(none) \(en)")
            }
            // English as spelled: from the table's own spellings, whatever the person's languages
            for sp in [["en"], ["hu"], ["cs", "fi"]] {
                expect(Emoji.plain("what", spellings: sp).first == "🤔", "plain what \(sp): \(Emoji.plain("what", spellings: sp))")
                expect(Emoji.plain("Sorry", spellings: sp).first == "🙏", "plain Sorry \(sp): \(Emoji.plain("Sorry", spellings: sp))")
                expect(Emoji.plain("why", spellings: sp).contains("❓"), "plain why \(sp): \(Emoji.plain("why", spellings: sp))")
                expect(Emoji.plain("the", spellings: sp).isEmpty, "plain the \(sp): \(Emoji.plain("the", spellings: sp))")
                // another language's whole word, with no spelling of it set
                expect(Emoji.plain("bocs", spellings: sp).first == "🙏", "plain bocs \(sp): \(Emoji.plain("bocs", spellings: sp))")
                expect(Emoji.plain("bocsika", spellings: sp).first == "🙏", "plain bocsika \(sp): \(Emoji.plain("bocsika", spellings: sp))")
                expect(Emoji.plain("miert", spellings: sp).contains("🥺"), "plain miert \(sp): \(Emoji.plain("miert", spellings: sp))")
                expect(Emoji.plain("kutya", spellings: sp).contains("🐶"), "plain kutya \(sp): \(Emoji.plain("kutya", spellings: sp))")
            }
        }
        do {   // what a keyboard offers: the best fitting first, the weak hits left out, nothing under three letters
            let all = Emoji.languages
            func offer(_ w: String) -> [String] { Emoji.offer(w, diafon: true, spellings: ["hu", "en"], languages: all, limit: 6) }
            expect(offer("viz").prefix(3).contains("💧"), "offer viz (víz, before the words viz begins): \(offer("viz"))")
            expect(offer("haz").first == "🏠", "offer haz: \(offer("haz"))")
            expect(offer("dog").prefix(2).contains("🐶") && offer("dog").first == "🐕", "offer dog, the emoji named dog first: \(offer("dog"))")
            expect(offer("haj").first == "💇", "offer haj, the Hungarian word before the English hi: \(offer("haj"))")
            expect(!offer("house").contains("🐛") && !offer("very").contains("🩸") && !offer("sok").contains("🧃"), "offer: another language's look-alike left out")
            expect(offer("jo").isEmpty && offer("ok").isEmpty && offer("no").isEmpty, "offer: nothing for two letters")
            for w in ["nagyon", "mindig", "holnap", "tegnap", "valami", "semmi", "most", "egyszeru", "soha", "faj", "mind", "gyere", "laza", "varj", "ido", "stb",
                      "today", "always", "never", "something", "need", "want", "take", "shop"] {
                expect(!offer(w).isEmpty, "offer \(w): nothing")
            }
            expect(offer("penzt").contains("💰") && offer("napot").first == "☀️" && offer("minutes").first == "⏱️", "offer, a word with an ending: \(offer("penzt")) \(offer("napot")) \(offer("minutes"))")
            for w in ["ezvan", "sorry", "sry", "bocs", "bocsika", "passz", "nemtom"] {
                expect(offer(w).contains("🤷"), "offer \(w), the shrug: \(offer(w))")
            }
            // the Diafon form as typed (sqrag: ṣrag, kowsi: kösi) and a spelling typed with its escape (sorryy: sorry)
            expect(offer("sqrag").contains("🤷") && offer("kowsi").contains("🙏"), "offer, the Diafon form: \(offer("sqrag")) \(offer("kowsi"))")
            expect(offer("sorryy") == offer("sorry") && offer("sorryy").contains("🙏"), "offer, an escaped spelling: \(offer("sorryy"))")
            expect(offer("happyy") == offer("happy") && offer("happyy").contains("😀"), "offer, escaped: \(offer("happyy"))")
            expect(offer("bele").isEmpty && offer("akkor").isEmpty, "offer, no stem of another language: \(offer("bele")) \(offer("akkor"))")
            // the error list (data/emoji_not.yaml): a look-alike's word is offered nothing, to a person who writes that language
            expect(offer("legyen").isEmpty && offer("volt").isEmpty && offer("have").isEmpty, "offer, the error list: \(offer("legyen")) \(offer("volt")) \(offer("have"))")
            expect(!Emoji.offer("legy", diafon: true, spellings: ["hu"], languages: all).isEmpty, "offer légy: the fly stays")
            expect(offer("say").first == "🗣️" && offer("jol").prefix(2).contains("👍"), "offer, own emoji put the look-alikes out: \(offer("say")) \(offer("jol"))")
            expect(offer("high").first == "🔝" && offer("sit").first == "🪑" && offer("peace").first == "✌️", "offer, an English word before the one it sounds like: \(offer("high")) \(offer("sit")) \(offer("peace"))")
            expect(Emoji.offer("kutya", diafon: false, spellings: ["hu"], languages: ["hu"]).prefix(2).contains("🐶"), "offer kutya, conversion off")
        }
        do {   // the emoji next to the cursor, offered again
            expect(Emoji.last(of: "ok ❤️") == "❤️", "last of ok ❤️")
            expect(Emoji.last(of: "🐶🐕") == "🐕", "last of 🐶🐕")
            expect(Emoji.last(of: "🇭🇺") == "🇭🇺" && Emoji.last(of: "👨‍👩‍👧") == "👨‍👩‍👧" && Emoji.last(of: "1️⃣") == "1️⃣", "last: a flag, a family, a keycap")
            expect(Emoji.last(of: "🐶 ") == nil && Emoji.last(of: "a1") == nil && Emoji.last(of: "#") == nil && Emoji.last(of: "©") == nil
                   && Emoji.last(of: "") == nil && Emoji.last(of: nil) == nil, "last: none after a space, a letter, a digit, a sign")
        }
        do {   // the emoji table: a word in Diafon letters, from any language, most used first, then its prefixes
            expect(Emoji.choices("hárt").first == "❤️", "emoji hárt: \(Emoji.choices("hárt"))")
            expect(Emoji.choices("Sív").first == "❤️", "emoji Sív (szív, any case): \(Emoji.choices("Sív"))")
            expect(Emoji.choices("kuța").prefix(2) == ["🐶", "🐕"], "emoji kuța: \(Emoji.choices("kuța"))")
            expect(Emoji.choices("dóg").first == "🐶", "emoji dóg (English dog): \(Emoji.choices("dóg"))")
            expect(Emoji.choices("p̓es").first == "🐶", "emoji p̓es (Polish pies): \(Emoji.choices("p̓es"))")
            expect(Emoji.choices("hár").contains("❤️"), "emoji hár, a prefix of hárt: \(Emoji.choices("hár"))")
            expect(Emoji.choices("ha", prefixFrom: 3).allSatisfy { Emoji.choices("ha").contains($0) }, "emoji ha: exact only")
            expect(Emoji.choices("ẅẅẅẅ").isEmpty, "emoji ẅẅẅẅ: none")
            expect(Emoji.choices("kuțával").first == "🐶", "emoji kuțával, the stem kuța: \(Emoji.choices("kuțával"))")
            expect(Emoji.choices("c̣igát").contains("🐌"), "emoji c̣igát, the stem c̣iga: \(Emoji.choices("c̣igát"))")
            // the keyboard's own language first: its hand picks, its other words, then the rest
            expect(Emoji.choices("ṣír", languages: ["hu"]).prefix(2) == ["😭", "😢"], "emoji ṣír, Hungarian first: \(Emoji.choices("ṣír", languages: ["hu"]))")
            expect(Emoji.choices("igen", languages: ["hu"]).prefix(2) == ["👍", "✅"], "emoji igen, the hand picks: \(Emoji.choices("igen", languages: ["hu"]))")
            expect(Emoji.choices("boc̣i", languages: ["hu"]).first == "🙏", "emoji boc̣i: \(Emoji.choices("boc̣i", languages: ["hu"]))")
            expect(Emoji.choices("pók", languages: ["hu"]).first == "🕷️", "emoji pók, past the most used: \(Emoji.choices("pók", languages: ["hu"]))")
            expect(Emoji.choices("dóg", languages: ["hu"]).first == "🐶", "emoji dóg on a Hungarian keyboard: \(Emoji.choices("dóg", languages: ["hu"]))")
            expect(Emoji.plain("sajna", spellings: ["hu"], languages: ["hu"]).prefix(3) == ["😔", "😕", "🙁"], "plain sajna: \(Emoji.plain("sajna", spellings: ["hu"], languages: ["hu"]))")
            expect(Emoji.choices("mad̦arorság").first == "🇭🇺", "emoji mad̦arorság: \(Emoji.choices("mad̦arorság"))")
            expect(Emoji.choices(D.render("kutya")).first == "🐶", "emoji for the keys kutya: \(Emoji.choices(D.render("kutya")))")
            expect(Emoji.plain("kutyaval", spellings: ["hu"]).first == "🐶", "plain kutyaval: \(Emoji.plain("kutyaval", spellings: ["hu"]))")
        }
        for mode in modes {   // emoticons: read from the keys typed since the space, the marked D included
            for (keys, want, left) in [("ok :D", "😃", "ok "), (":)", "🙂", ""), ("a <3", "❤️", "a "), ("x :P", "😛", "x "), ("xD", "😆", "")] {
                for plain in [false, true] {
                    let ed = StringEditor(), s = session(ed, mode)
                    for c in keys { if plain { s.typePlain(c) } else { s.type(c) } }
                    let list = Emoji.emoticons[s.run]
                    expect(list?.first == want, "emoticon \(keys.debugDescription) \(mode) plain \(plain): run \(s.run.debugDescription)")
                    s.replaceRun(with: want)
                    expect(ed.display == left + want && ed.marked.isEmpty, "emoticon pick \(keys.debugDescription) \(mode) plain \(plain): \(ed.display.debugDescription)")
                }
            }
            let ed = StringEditor(), s = session(ed, mode)
            for c in "f(:)" { s.type(c) }
            expect(Emoji.emoticons[s.run] == nil, "emoticon inside a word: none")
            for c in " :" { s.type(c) }; s.backspace(); s.type("(")
            expect(s.run == "(", "run after a backspace: \(s.run.debugDescription)")
            Session.settle = 10                              // a lagging host: the marked D not in its context yet
            let lag = StringEditor(), t = session(lag, mode)
            for c in "hi :D" { t.type(c) }
            t.replaceRun(with: "😃")
            expect(lag.display == "hi 😃", "emoticon pick while settling \(mode): \(lag.display.debugDescription)")
            Session.settle = 0
            let moved = StringEditor(), u = session(moved, mode)
            for c in ":D" { u.type(c) }
            u.flush(); moved.text += " z"                    // the person typed elsewhere: the run is not there
            u.replaceRun(with: "😃")
            expect(moved.display == ":D z😃", "emoticon pick after an outside edit \(mode): \(moved.display.debugDescription)")
        }
        do {   // unknown context leaves the tail alone
            final class Blind: TextSink {
                let ed = StringEditor()
                func insertText(_ t: String) { ed.insertText(t) }
                func deleteBackward() { ed.deleteBackward() }
                func setMarkedText(_ t: String) { ed.setMarkedText(t) }
                func unmarkText() { ed.unmarkText() }
                var contextBefore: String? { nil }
            }
            let b = Blind(), s = session(b, .replace)
            for c in "ny" { s.type(c) }
            s.editorChanged()
            expect(s.pending == "ny", "blind context kept the tail")
        }

        if failures.isEmpty { print("session holds \(checks) checks"); exit(0) }
        for f in failures.prefix(30) { print(f) }
        print("\(failures.count) of \(checks) checks failed")
        exit(1)
    }
}
