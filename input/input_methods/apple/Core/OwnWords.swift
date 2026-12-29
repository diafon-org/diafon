// The person's own words: a word and what the strip offers for it first, one
// or more emoji or a link (a GIF's address: the app typed into shows it as it
// shows any link). Saved from a text: the word and its emoji or link, selected
// together (`ezvan 🤷`, `nice https://…/nice.gif`); the emoji come from any
// keyboard or are pasted. Nothing is fetched and nothing leaves the device: a
// link is written as text. Kept in the input method's own defaults, so each
// device has its own list.
import Foundation

enum OwnWords {
    /// Where the list is kept; the check puts a store of its own here.
    static var read: () -> [String: [String]] = { UserDefaults.standard.dictionary(forKey: "ownWords") as? [String: [String]] ?? [:] }
    static var write: ([String: [String]]) -> Void = { UserDefaults.standard.set($0, forKey: "ownWords") }

    /// The list, by word as saved (lower case).
    static var all: [(word: String, values: [String])] {
        read().map { (word: $0.key, values: $0.value) }.sorted { $0.word < $1.word }
    }

    private static func norm(_ s: String) -> String { s.lowercased().precomposedStringWithCanonicalMapping }

    static func isEmoji(_ c: Character) -> Bool {
        guard let first = c.unicodeScalars.first else { return false }
        let p = first.properties
        return p.isEmojiPresentation || (p.isEmoji && c.unicodeScalars.contains { $0.value == 0xFE0F })
    }

    static func isLink(_ s: String) -> Bool {
        let l = s.lowercased()
        return (l.hasPrefix("https://") || l.hasPrefix("http://")) && l.count > 10 && !l.contains(" ")
    }

    /// A selection that is a word and its emoji or links: `ezvan 🤷`, `ezvan 🤷😅`,
    /// `nice https://…`. Anything else (two words, a word alone) is no such thing.
    /// iOS hands a keyboard the selection with a full stop before a capital turned
    /// into two spaces (…/v1.Y2lk… arrives as …/v1  Y2lk…: seen on a device, in a
    /// GIF's address). An address holds no space, so where the selection does not
    /// read as it is, two spaces inside it are read as that full stop.
    static func parse(_ selection: String) -> (word: String, values: [String])? {
        if let own = read(selection) { return own }
        guard selection.contains("  "), let space = selection.firstIndex(where: { $0.isWhitespace }) else { return nil }
        var rest = String(selection[space...]), mended = ""
        while let r = rest.range(of: "  ") {
            let before = rest[..<r.lowerBound], after = rest[r.upperBound...]
            let inside = before.last.map { !$0.isWhitespace } == true && after.first.map { !$0.isWhitespace } == true
            mended += String(before) + (inside ? "." : "  ")
            rest = String(after)
        }
        return read(String(selection[..<space]) + mended + rest)
    }

    private static func read(_ selection: String) -> (word: String, values: [String])? {
        let parts = selection.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard parts.count >= 2, let word = parts.first, word.count <= 40,
              word.contains(where: { $0.isLetter }), !word.contains(where: isEmoji), !isLink(word) else { return nil }
        var values: [String] = []
        for p in parts.dropFirst() {
            if isLink(p) {
                values.append(p)
            } else if p.allSatisfy(isEmoji) {
                values += p.map(String.init)
            } else {
                return nil
            }
        }
        var seen = Set<String>()
        values = values.filter { seen.insert($0).inserted }
        return values.isEmpty ? nil : (norm(word), Array(values.prefix(8)))
    }

    static func save(_ word: String, _ values: [String]) {
        var all = read()
        all[norm(word)] = values
        write(all)
    }

    static func remove(_ word: String) {
        var all = read()
        all[norm(word)] = nil
        write(all)
    }

    /// The bare letters of a word: no marks, as a word typed without accents reads.
    private static func bare(_ s: String) -> String {
        String(String.UnicodeScalarView(s.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            switch $0.properties.generalCategory {
            case .lowercaseLetter, .uppercaseLetter, .otherLetter: return true
            default: return false
            }
        }))
    }

    /// What a word offers: looked up as typed (its keys) and as shown (what the keys
    /// write, so a Diafon word and an escaped one are found too); failing both, on
    /// the bare letters, so a word saved with accents is found typed without them.
    static func lookup(typed: String, shown: String) -> [String] {
        let all = read()
        guard !all.isEmpty, !typed.isEmpty else { return [] }
        for k in [norm(typed), norm(shown)] { if let v = all[k] { return v } }
        let bares = Set([bare(typed), bare(shown)].filter { $0.count >= 2 })
        guard !bares.isEmpty else { return [] }
        for (k, v) in all.sorted(by: { $0.key < $1.key }) where bares.contains(bare(k)) { return v }
        return []
    }

    /// What the strip shows for a value: an emoji as it is, a link as a short name
    /// (GIF for a picture's address, else its site).
    static func label(_ value: String) -> String {
        guard isLink(value) else { return value }
        let l = value.lowercased()
        let path = l.split(separator: "?").first.map(String.init) ?? l
        if path.hasSuffix(".gif") || l.contains("giphy.") || l.contains("tenor.") { return "GIF" }
        let host = URL(string: value)?.host ?? "link"
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
