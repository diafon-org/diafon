// Emoji as word choices (data/emoji.json, from scripts/gen_emoji.py): the
// emoji a typed word names, in any language of the table, offered like a
// syllable's characters; nothing changes in the text unless one is picked.
// `offer` is what the keyboards show: every way the word may be meant (Diafon
// keys, the person's spellings with or without accents, an English word, the
// words it begins, its stem) scored by how well the word names the emoji, how
// it was found and whose word it is; the best first, the weak ones left out,
// nothing under three letters. The everyday words of data/emoji_words.yaml
// score highest; the words of data/emoji_not.yaml (the error list: they found
// only look-alikes) are offered nothing. `choices` and `plain` are the two older lookups, by language
// and use alone; the check still reads the table through them. Loaded once,
// lazily: from $DIAFON_EMOJI (the check) or the bundle.
import Foundation

enum Emoji {
    /// A word's pairs: the emoji's place in `rank` * 1024 + how well the word names it * 256
    /// (3 a hand pick, 2 the emoji's own name, 1 a keyword, 0 a word of a longer name) + the
    /// bits of the languages that name it so (bit i: langs[i]) and the hand pick's (`hand`),
    /// by place.
    private struct Index { let words: [String: [Int]]; let keys: [String] }
    private struct Table { let rank: [String]; let langs: [String]; let spell: [String: String]; let exact: Index; let base: Index; let plainVowels: Index; let not: [String: Set<String>]; let picked: [String: [Int]] }
    private static let hand = 128

    /// The bits of the languages whose words come first.
    private static func bits(_ languages: [String], _ t: Table) -> Int {
        languages.reduce(0) { $0 | (t.langs.firstIndex(of: $1).map { 1 << $0 } ?? 0) }
    }

    /// Pairs of one emoji joined: one pair, with the bits of all and the best naming
    /// (above the bits, as in a pair).
    private static func joined(_ pairs: [Int]) -> [Int: Int] {
        var out: [Int: Int] = [:]
        for p in pairs {
            let old = out[p >> 10] ?? 0
            out[p >> 10] = max(old >> 8, p >> 8 & 3) << 8 | old & 255 | p & 255
        }
        return out
    }

    /// Places in `rank`, the wanted languages' first (their hand picks foremost) when
    /// `own` is true, the others' when false; each part most used first.
    private static func part(_ pairs: [Int: Int], _ want: Int, own: Bool) -> [Int] {
        let mine = pairs.filter { ($0.value & want != 0) == own }
        return mine.keys.sorted { a, b in
            let ha = own && mine[a]! & hand != 0, hb = own && mine[b]! & hand != 0
            return ha != hb ? ha : a < b
        }
    }

    /// Places in `rank`, the hand picks first, each part most used first: for a word
    /// found as spelled, whose language is known by the spelling.
    private static func picksFirst(_ pairs: [Int: Int]) -> [Int] {
        pairs.keys.sorted { a, b in
            let ha = pairs[a]! & hand != 0, hb = pairs[b]! & hand != 0
            return ha != hb ? ha : a < b
        }
    }

    /// A Diafon word on its bare letters alone: no marks, no tone signs, as a word
    /// typed without accents reads (szemuveg for szemüveg).
    static func base(_ t: String) -> String {
        var v = String.UnicodeScalarView()
        for u in t.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            switch u.properties.generalCategory {
            case .lowercaseLetter, .uppercaseLetter, .otherLetter: v.append(u)      // marks, tone signs and digits fall away
            default: break
            }
        }
        return String(v)
    }

    /// A Diafon word with its vowels bare and its consonants as they are: what a word
    /// typed without accents reads as in a language whose accents are on the vowels
    /// (viz for víz; s is not ș).
    static func plainVowels(_ t: String) -> String {
        var v = String.UnicodeScalarView(), vowel = false
        for u in t.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            switch u.properties.generalCategory {
            case .lowercaseLetter, .uppercaseLetter, .otherLetter: v.append(u); vowel = "aeiouyəɨøœæɛɔ".unicodeScalars.contains(u)
            case .nonspacingMark: if !vowel { v.append(u) }
            default: break
            }
        }
        return String(v).precomposedStringWithCanonicalMapping
    }

    /// A Diafon word as the table keys it: lower case, no tone signs.
    private static func key(_ t: String) -> String {
        var v = String.UnicodeScalarView()
        for u in t.lowercased().unicodeScalars where u.properties.generalCategory != .modifierLetter && u.properties.generalCategory != .modifierSymbol
            && u.properties.generalCategory != .decimalNumber { v.append(u) }
        return String(v).precomposedStringWithCanonicalMapping
    }

    private static let table: Table? = {
        let urls = [ProcessInfo.processInfo.environment["DIAFON_EMOJI"].map { URL(fileURLWithPath: $0) },
                    Diafon.resource("emoji.json")].compactMap { $0 }
        for url in urls {
            guard let data = try? Data(contentsOf: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            let words = json["words"] as? [String: [Int]] ?? [:]
            var based: [String: [Int]] = [:]
            for (k, v) in words { based[base(k), default: []] += v }
            let b = based.mapValues { v in joined(v).map { $0.key << 10 | $0.value }.sorted() }
            var voweled: [String: [Int]] = [:]
            for (k, v) in words { voweled[plainVowels(k), default: []] += v }
            let pv = voweled.mapValues { v in joined(v).map { $0.key << 10 | $0.value }.sorted() }
            return Table(rank: json["rank"] as? [String] ?? [], langs: json["langs"] as? [String] ?? [], spell: json["spell"] as? [String: String] ?? [:],
                         exact: Index(words: words, keys: words.keys.sorted()), base: Index(words: b, keys: b.keys.sorted()),
                         plainVowels: Index(words: pv, keys: pv.keys.sorted()),
                         not: (json["not"] as? [String: [String]] ?? [:]).mapValues(Set.init), picked: json["picked"] as? [String: [Int]] ?? [:])
        }
        return nil
    }()

    /// The table's languages: all of them wanted is none preferred (the hand picks of
    /// each foremost, then the most used).
    static var languages: [String] { table?.langs ?? [] }

    /// The emoji a typed word names, then (from `prefixFrom` letters) those of the
    /// words it begins, each part most used first; those that `languages` (codes)
    /// name so before the other languages'. The word is in Diafon letters; case
    /// and tones do not count.
    static func choices(_ word: String, languages: [String] = [], limit: Int = 16, prefixFrom: Int = 3) -> [String] {
        guard let t = table, !word.isEmpty else { return [] }
        return lookup([key(word)], t.exact, prefixFrom, bits(languages, t)).prefix(limit).map { t.rank[$0] }
    }

    /// A word typed in a language's usual letters, likely without its accents (kutya,
    /// sziv, cool). Read by each of `spellings` (stage codes, the person's own first),
    /// in full and on base letters; as an English word of the table (what: English has
    /// no reading by rule, the table carries its words as spelled); and by the table's
    /// other languages, which count only where the whole word is one of theirs (bocs on
    /// a keyboard that is not Hungarian). The word read in full comes first, then the
    /// English one, then the own spellings' bare letters and prefixes, then the others';
    /// with every language wanted, the English one and the others' stand together.
    static func plain(_ word: String, spellings: [String], languages: [String] = [], limit: Int = 16, prefixFrom: Int = 3) -> [String] {
        guard let t = table, !word.isEmpty else { return [] }
        let typed = word.lowercased().precomposedStringWithCanonicalMapping
        func read(_ code: String) -> String { key(Diafon.shared.convert(typed, "stage:" + code, "script")) }
        var forms: [String] = [], keys: [String] = []
        for code in spellings {
            let f = read(code), k = base(f)
            if !f.isEmpty, !forms.contains(f) { forms.append(f) }
            if !k.isEmpty, !keys.contains(k) { keys.append(k) }
        }
        let want = bits(languages, t), exact = joined(forms.flatMap { t.exact.words[$0] ?? [] })
        let english = joined(t.spell[typed].flatMap { t.exact.words[$0] } ?? [])
        // the other languages: the whole word, with or without its accents, where that
        // language itself names an emoji by it
        var others: [Int] = []
        for (i, code) in t.langs.enumerated() where !spellings.contains(code) && Prefs.spelled(code) {
            let f = read(code)
            for p in (t.exact.words[f] ?? []) + (t.base.words[base(f)] ?? []) where p & (1 << i) != 0 { others.append(p) }
        }
        let other = joined(others)
        // with no language preferred (all wanted: the Diafon keyboard) English stands with
        // the other languages, not before them (sir: the Hungarian 😭 and the English 🫡)
        let none = want & (1 << t.langs.count) - 1 == (1 << t.langs.count) - 1
        var out: [Int] = []
        for i in part(exact, want, own: true) + part(exact, want, own: false)
            + (none ? picksFirst(english.merging(other) { $0 | $1 }) : picksFirst(english))
            + lookup(keys, t.base, prefixFrom, want)
            + (none ? [] : picksFirst(other))
        where !out.contains(i) { out.append(i) }
        return out.prefix(limit).map { t.rank[$0] }
    }

    /// A word shorter than this gets no emoji: two letters begin too many words and are
    /// rarely one that names something.
    static let shortest = 3

    /// What a keyboard offers for the word being typed (`typed`: its keys), the most
    /// fitting first. Every way the word may be meant is tried: as Diafon keys
    /// (`diafon`), as spelled in the person's own languages (`spellings`), as an English
    /// word of the table, as a whole word of the table's other languages; each also on
    /// its bare letters (viz for víz); then the words it begins, and failing all, its
    /// longest stem. An emoji's score is the best of its hits:
    ///   how the word names it   hand pick 1, the emoji's name 0.9, a keyword 0.7, a word of a longer name 0.4
    ///   how the word was found  whole 1, with bare vowels 0.6 (viz: víz), on bare letters altogether 0.35,
    ///                           begun 0.8 x the part typed; with none of
    ///                           these, a stem 0.6 x the part kept (pénzt: pénz), an English word
    ///                           without its ending 0.8 (minutes: minute)
    ///   whose word it is        the person's languages (or the keyboard's own) 1, another language 0.5;
    ///                           found by a language's spelling but not that language's word 0.85
    ///                           (haj typed: the Hungarian hair before the English hi it sounds like)
    /// Equal scores go by use. What scores under `near` of the best, or under `floor`, is
    /// left out: a word that names the emoji is not followed by another language's
    /// look-alike or by a long word that merely starts the same.
    static func offer(_ typed: String, diafon: Bool, spellings: [String], languages: [String] = [], limit: Int = 16) -> [String] {
        guard let t = table else { return [] }
        let word = typed.lowercased().precomposedStringWithCanonicalMapping
        guard base(word).count >= shortest else { return [] }
        // keys with an escape (sorryy: sorry) write a word as usually spelled: plain letters,
        // not the keys typed. That word is looked up, as a spelling
        if diafon {
            let shown = Diafon.shared.render(typed, tones: false).lowercased()
            if shown != word, !shown.isEmpty, shown.allSatisfy({ $0.isASCII && $0.isLetter }) {
                return offer(shown, diafon: false, spellings: spellings, languages: languages, limit: limit)
            }
        }
        let all = (1 << t.langs.count) - 1
        // the error list: a word known to find only look-alikes, in a language the person
        // writes (or the keyboard's own), is offered nothing
        let writes = spellings + (languages.count < t.langs.count ? languages : [])
        if writes.contains(where: { t.not[$0]?.contains(base(word)) == true }) { return [] }
        var mine = bits(spellings, t)
        let kb = bits(languages, t) & all
        if kb != all { mine |= kb }                           // a language's keyboard: its own too
        if mine == 0 { mine = all }
        var score: [Int: Double] = [:]
        func hit(_ pairs: [Int], _ found: Double, only: Int = 0, by: Int = 0) {
            for (i, v) in joined(pairs) where only == 0 || v & only != 0 {
                let named = [0.4, 0.7, 0.9, 1.0][v >> 8]
                let s = named * found * (v & mine != 0 ? 1 : 0.5) * (by != 0 && v & by == 0 ? 0.85 : 1)
                if s > score[i] ?? 0 { score[i] = s }
            }
        }
        func read(_ code: String) -> String { key(Diafon.shared.convert(word, "stage:" + code, "script")) }
        // the readings: in full (the exact table) and on bare letters (the base table)
        // and the languages whose spelling reads the typed word so
        var full: [String] = [], soft: [String] = [], bare: [String] = []
        var by: [String: Int] = [:], bySoft: [String: Int] = [:], byBare: [String: Int] = [:]
        func add(_ f: String, _ lang: Int) {
            let b = base(f), pv = plainVowels(f)
            if !f.isEmpty, !full.contains(f) { full.append(f) }
            if !pv.isEmpty, !soft.contains(pv) { soft.append(pv) }
            if !b.isEmpty, !bare.contains(b) { bare.append(b) }
            by[f, default: 0] |= lang; byBare[b, default: 0] |= lang; bySoft[pv, default: 0] |= lang
        }
        for code in spellings where Prefs.spelled(code) { add(read(code), bits([code], t)) }      // English is read by the table's own spellings
        if diafon { add(key(Diafon.shared.render(typed, tones: false)), 0) }
        // an English word as spelled: where it has hand picks of its own, the picks of a
        // word that only sounds the same stand behind them (high: not the wave of hi)
        if let pairs = t.exact.words[t.spell[word] ?? word], t.spell[word] != nil || t.picked[word] != nil {
            let en = bits(["en"], t)
            if let own = t.picked[word] {
                hit(pairs.filter { own.contains($0 >> 10) }, 1, only: en)
                hit(pairs.filter { !own.contains($0 >> 10) }, 0.85, only: en)
            } else {                                          // none of its own: the hand picks there are another word's (peace: piece)
                hit(pairs.filter { $0 & hand == 0 }, 1, only: en)
                hit(pairs.filter { $0 & hand != 0 }, 0.6, only: en)
            }
        }
        let english = t.spell[word] != nil || t.picked[word] != nil
        for f in full { hit(t.exact.words[f] ?? [], english && by[f] == 0 ? 0.6 : 1, by: by[f] ?? 0) }
        for v in soft { hit(t.plainVowels.words[v] ?? [], 0.6, by: bySoft[v] ?? 0) }
        for b in bare { hit(t.base.words[b] ?? [], 0.35, by: byBare[b] ?? 0) }
        // the table's other languages: the whole word, where that language itself names by it
        for (i, code) in t.langs.enumerated() where !spellings.contains(code) && Prefs.spelled(code) {
            let f = read(code)
            hit(t.exact.words[f] ?? [], 1, only: 1 << i)
            hit(t.plainVowels.words[plainVowels(f)] ?? [], 0.6, only: 1 << i)
            hit(t.base.words[base(f)] ?? [], 0.35, only: 1 << i)
        }
        // the words it begins: the more of the word is typed, the better
        func begun(_ k: String, _ ix: Index, _ found: Double, _ by: [String: Int]) {
            var lo = 0, hi = ix.keys.count
            while lo < hi { let mid = (lo + hi) / 2; if ix.keys[mid] < k { lo = mid + 1 } else { hi = mid } }
            let scalars = k.unicodeScalars, n = Double(base(k).count)
            while lo < ix.keys.count, ix.keys[lo].unicodeScalars.starts(with: scalars) {
                let other = ix.keys[lo]
                if other != k, other.hasPrefix(k) { hit(ix.words[other] ?? [], found * 0.8 * n / Double(max(base(other).count, 1)), by: by[k] ?? 0) }
                lo += 1
            }
        }
        for f in full { begun(f, t.exact, 1, by) }
        for v in soft { begun(v, t.plainVowels, 0.6, bySoft) }
        if !score.values.contains(where: { $0 >= floor }) {   // nothing worth showing: a word with a suffix, its longest stem
            func stem(_ f: String, _ ix: Index, _ found: Double, _ by: [String: Int]) {
                let c = Array(f.decomposedStringWithCanonicalMapping.unicodeScalars)
                let letters = c.map { $0.properties.generalCategory != .nonspacingMark }
                let whole = Double(letters.filter { $0 }.count)
                // a stem counts where the language that reads the typed word so names by it
                // (bele is not the English bell), or one of the person's for Diafon keys; four
                // letters of it, or three with an ending of one or two (napot: nap)
                let lang = by[f] ?? 0
                for n in stride(from: c.count - 1, through: 1, by: -1) {
                    let kept = letters[..<n].filter { $0 }.count
                    guard kept >= stemFrom || (kept >= shortest && lang != 0 && Int(whole) - kept <= 2) else { break }
                    var v = String.UnicodeScalarView(); v.append(contentsOf: c[..<n])
                    if let hits = ix.words[String(v).precomposedStringWithCanonicalMapping] {
                        hit(hits, found * 0.6 * Double(kept) / whole, only: lang != 0 ? lang : mine)
                        if score.values.contains(where: { $0 >= floor }) { break }
                    }
                }
            }
            for f in full { stem(f, t.exact, 1, by) }
            for v in soft { stem(v, t.plainVowels, 0.8, bySoft) }
            // an English word as spelled, without its ending (minutes, working, wanted)
            for end in ["s", "es", "ed", "d", "ing", "ly"] where word.hasSuffix(end) && word.count - end.count >= shortest {
                let w = String(word.dropLast(end.count))
                hit(t.exact.words[t.spell[w] ?? w] ?? [], 0.8, only: bits(["en"], t))
            }
        }
        guard let best = score.values.max() else { return [] }
        let least = max(floor, best * near)
        return score.filter { $0.value >= least - 1e-9 }.sorted { a, b in
            abs(a.value - b.value) > 1e-9 ? a.value > b.value : a.key < b.key
        }.prefix(limit).map { t.rank[$0.key] }
    }
    static let floor = 0.25, near = 0.6

    /// A stem is at least this long: shorter ones match too much (kuțát: kuța, not kut).
    static let stemFrom = 4

    /// The keys' own emoji, then (from `prefixFrom` letters) those of the keys they
    /// begin, each part most used first; with neither, those of the longest stem
    /// a key begins with, so a word with a suffix finds its stem's. In each case the
    /// emoji of the wanted languages' words (`want`, their bits) come before the others'.
    private static func lookup(_ keys: [String], _ ix: Index, _ prefixFrom: Int, _ want: Int) -> [Int] {
        let own = joined(keys.flatMap { ix.words[$0] ?? [] })
        var begun: [Int] = []
        for key in keys where key.count >= prefixFrom {
            // the keys are sorted: the ones that begin with the word are one run
            var lo = 0, hi = ix.keys.count
            while lo < hi { let mid = (lo + hi) / 2; if ix.keys[mid] < key { lo = mid + 1 } else { hi = mid } }
            // the run is by code point, as the order is; a key in it that only shares the
            // letter under a mark (man̦… for man) is passed over, not taken for the run's end
            let scalars = key.unicodeScalars
            while lo < ix.keys.count, ix.keys[lo].unicodeScalars.starts(with: scalars) {
                if ix.keys[lo] != key, ix.keys[lo].hasPrefix(key) { begun += ix.words[ix.keys[lo]] ?? [] }
                lo += 1
            }
        }
        let more = joined(begun)
        if own.isEmpty, more.isEmpty {
            var best: (Int, [Int])? = nil
            for key in keys {
                // cut by code point, marks apart, so a stem's final vowel is found under the
                // length a suffix gave it (kuțával: kuțá is kuța and an acute)
                let c = Array(key.decomposedStringWithCanonicalMapping.unicodeScalars)
                let letters = c.map { $0.properties.generalCategory != .nonspacingMark }
                for n in stride(from: c.count - 1, through: 1, by: -1) where n > (best?.0 ?? 0) {
                    guard letters[..<n].filter({ $0 }).count >= stemFrom else { break }
                    var v = String.UnicodeScalarView(); v.append(contentsOf: c[..<n])
                    if let hit = ix.words[String(v).precomposedStringWithCanonicalMapping] { best = (n, hit); break }
                }
            }
            let stem = joined(best?.1 ?? [])
            return part(stem, want, own: true) + part(stem, want, own: false)
        }
        // the word's own emoji, then those of the words it begins; all of the wanted
        // languages' before any of the others' (sír: 😭 before the pizza another language names so)
        var out: [Int] = []
        for i in part(own, want, own: true) + part(more, want, own: true) + part(own, want, own: false) + part(more, want, own: false)
        where !out.contains(i) { out.append(i) }
        return out
    }

    /// The emoji a text ends with, if it ends with one: the one next to the cursor,
    /// offered again so that a tap repeats it. A digit or a sign that only may be
    /// drawn as an emoji (1, #, ©) is one with its variation selector alone.
    static func last(of text: String?) -> String? {
        guard let c = text?.last, let first = c.unicodeScalars.first else { return nil }
        let p = first.properties
        guard p.isEmojiPresentation || (p.isEmoji && c.unicodeScalars.contains { $0.value == 0xFE0F }) else { return nil }
        return String(c)
    }

    /// The classic emoticons, offered when what was typed since the last space is one
    /// (Session.run, the keys themselves: the host's context lags behind them).
    static let emoticons: [String: [String]] = [
        ":)": ["🙂", "😊"], ":-)": ["🙂", "😊"], "(:": ["🙂"], ":]": ["🙂"],
        ":D": ["😃", "😄", "😁"], ":-D": ["😃", "😄"], ";)": ["😉"], ";-)": ["😉"],
        ":(": ["🙁", "😞"], ":-(": ["🙁", "😞"], ":'(": ["😢", "😭"], ":'-(": ["😢"],
        ":P": ["😛", "😜"], ":p": ["😛", "😜"], ";P": ["😜"], ";p": ["😜"],
        ":O": ["😮", "😲"], ":o": ["😮"], ":*": ["😘", "😗"], ":-*": ["😘"],
        ":|": ["😐"], ":/": ["😕"], ":\\": ["😕"], ":S": ["😖"], ":$": ["😳"],
        "<3": ["❤️", "😍"], "</3": ["💔"], "^^": ["😊"], "^_^": ["😊"], "-_-": ["😑"],
        ">:(": ["😠", "😡"], "B)": ["😎"], "8)": ["😎"], "O:)": ["😇"], "o/": ["👋"], "\\o/": ["🙌"],
        ":+1:": ["👍"], "(y)": ["👍"], "xD": ["😆"], "XD": ["😆"], ":3": ["😺"],
    ]
}
