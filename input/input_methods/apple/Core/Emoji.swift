// Emoji as word choices (data/emoji.json, from scripts/gen_emoji.py): a word
// in Diafon letters -> the emoji its names give, in any language, most used
// first; from the third letter, also those of the words it begins; failing
// both, those of its longest stem (kuțával: kuța). The table knows which
// languages name an emoji by a word: the emoji of the keyboard's own
// language come first (the hand picks of data/emoji_words.yaml foremost),
// the other languages' after them. A word typed as usually spelled is read
// too (plain): by the person's own spellings, as an English word of the
// table, and by the table's other languages. Offered like a syllable's characters;
// nothing changes in the text unless one is picked. Loaded once, lazily:
// from $DIAFON_EMOJI (the check) or the bundle.
import Foundation

enum Emoji {
    /// A word's pairs: the emoji's place in `rank` * 256 + the bits of the languages that
    /// name it so (bit i: langs[i]) and the hand pick's (`hand`), by place.
    private struct Index { let words: [String: [Int]]; let keys: [String] }
    private struct Table { let rank: [String]; let langs: [String]; let spell: [String: String]; let exact: Index; let base: Index }
    private static let hand = 128

    /// The bits of the languages whose words come first.
    private static func bits(_ languages: [String], _ t: Table) -> Int {
        languages.reduce(0) { $0 | (t.langs.firstIndex(of: $1).map { 1 << $0 } ?? 0) }
    }

    /// Pairs of one emoji joined: one pair, with the bits of all.
    private static func joined(_ pairs: [Int]) -> [Int: Int] {
        var out: [Int: Int] = [:]
        for p in pairs { out[p >> 8, default: 0] |= p & 255 }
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
            let b = based.mapValues { v in joined(v).map { $0.key << 8 | $0.value }.sorted() }
            return Table(rank: json["rank"] as? [String] ?? [], langs: json["langs"] as? [String] ?? [], spell: json["spell"] as? [String: String] ?? [:],
                         exact: Index(words: words, keys: words.keys.sorted()), base: Index(words: b, keys: b.keys.sorted()))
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

    /// What a keyboard offers for the word being typed (`typed`: its keys). The word itself
    /// comes first, however it was meant: as Diafon keys (`diafon`), as spelled in the
    /// person's own languages, as an English word of the table; then the same on bare
    /// letters (viz for víz). Only after these the words it begins and the rest, as
    /// `choices` and `plain` give them: a short word's own emoji are not pushed out of
    /// sight by those of longer words that start alike.
    static func offer(_ typed: String, diafon: Bool, spellings: [String], languages: [String] = [], limit: Int = 16) -> [String] {
        guard let t = table, !typed.isEmpty else { return [] }
        let want = bits(languages, t), word = typed.lowercased().precomposedStringWithCanonicalMapping
        let written = diafon ? Diafon.shared.render(typed, tones: false) : nil
        var full = written.flatMap { t.exact.words[key($0)] } ?? [], bare: [Int] = []
        for code in spellings {
            let f = key(Diafon.shared.convert(word, "stage:" + code, "script"))
            full += t.exact.words[f] ?? []
            bare += t.base.words[base(f)] ?? []
        }
        full += t.spell[word].flatMap { t.exact.words[$0] } ?? []
        let a = joined(full), b = joined(bare)
        var out: [String] = []
        for e in (part(a, want, own: true) + part(a, want, own: false) + part(b, want, own: true) + part(b, want, own: false)).map({ t.rank[$0] })
            + (written.map { choices($0, languages: languages, limit: limit) } ?? [])
            + plain(typed, spellings: spellings, languages: languages, limit: limit)
        where !out.contains(e) { out.append(e) }
        return Array(out.prefix(limit))
    }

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
