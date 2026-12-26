// The Learn tab: the lessons of the Input page (web/input.js), with the same
// data (lessons.json, from web/lessons-data.js): a language's sounds in a few
// steps, each with its letters, example words and a practice. The texts
// mirror the page's; the practice takes any keyboard, since it reads the keys
// typed (or what a Diafon keyboard already wrote).
import SwiftUI

// MARK: the data

struct LessonForm: Decodable, Hashable { let f: String; let g: String; let ipa: [String]; let k: String }
struct LessonWord: Decodable, Hashable { let w: String; let t: String; let g: String; let x: String }
struct Lesson: Decodable { let key: String; let forms: [LessonForm]; let words: [LessonWord]; let drill: [LessonWord] }
struct LessonLanguage: Decodable {
    let name: String; let native: Double; let review: String
    let tones: [String: String]; let words: Bool; let lessons: [Lesson]
}

/// One thing to type in a practice: a word, or a letter where the language has no words yet.
struct DrillItem: Hashable {
    let prompt: String, note: String, keys: String, written: String, word: String?
    init(_ w: LessonWord) { prompt = w.w; note = w.x; keys = w.t; written = w.g; word = w.w }
    init(_ f: LessonForm) { prompt = f.ipa.map { "/\($0)/" }.joined(separator: " or "); note = ""; keys = f.f; written = f.g; word = nil }
}

final class Lessons: ObservableObject {
    static let shared = Lessons()
    let all: [String: LessonLanguage]
    /// The languages, the most spoken first, as the page lists them.
    let codes: [String]
    private let d = UserDefaults.standard

    @Published var code: String { didSet { d.set(code, forKey: "learn.language") } }
    @Published private(set) var done: Set<String> = []

    private init() {
        let data = Diafon.resource("lessons.json").flatMap { try? Data(contentsOf: $0) } ?? Data()
        let all = (try? JSONDecoder().decode([String: LessonLanguage].self, from: data)) ?? [:]
        let codes = all.keys.sorted { all[$0]!.native > all[$1]!.native }
        // the language used last, else the phone's first language that has lessons, else English
        let phone = Locale.preferredLanguages.map { String($0.prefix(2)).lowercased() }.first { all[$0] != nil }
        let stored = UserDefaults.standard.string(forKey: "learn.language").flatMap { all[$0] != nil ? $0 : nil }
        self.all = all
        self.codes = codes
        code = stored ?? phone ?? (all["en"] != nil ? "en" : codes.first ?? "")
        done = Set(d.stringArray(forKey: "learn.done") ?? [])
    }

    var language: LessonLanguage? { all[code] }
    /// The steps of the language in use: its lessons, the tones where it has them, capitals.
    var steps: [String] {
        guard let l = language else { return [] }
        return l.lessons.map(\.key) + (l.tones.isEmpty ? [] : ["tones"]) + ["caps"]
    }
    func lesson(_ key: String) -> Lesson? { language?.lessons.first { $0.key == key } }
    func items(_ key: String) -> [DrillItem] {
        guard let l = lesson(key) else { return [] }
        return l.drill.isEmpty ? l.forms.map(DrillItem.init) : l.drill.map(DrillItem.init)
    }

    func isDone(_ key: String) -> Bool { done.contains(code + ":" + key) }
    func setDone(_ key: String) {
        done.insert(code + ":" + key)
        d.set(Array(done), forKey: "learn.done")
    }
    /// The first step not done yet.
    var next: String? { steps.first { !isDone($0) } }

    static let title = ["letters": "The plain letters", "long": "A letter typed twice", "op:y": "The key y", "op:q": "The key q",
                        "op:w": "The key w", "two": "Two keys after a letter",
                        "seq": "Two letters for one sound", "tones": "Tones", "caps": "Capitals and plain text"]
}

// MARK: text with keys and Diafon in it

/// A sentence with `keys` in backticks and Diafon text in [[double brackets]], **bold** in stars.
func rich(_ s: String) -> Text {
    var out = Text(""), rest = Substring(s)
    func plain(_ t: Substring) { if !t.isEmpty { out = out + Text(String(t)) } }
    while let i = rest.firstIndex(where: { $0 == "`" || $0 == "[" || $0 == "*" }) {
        let open = rest[i...].hasPrefix("[[") ? "[[" : rest[i...].hasPrefix("**") ? "**" : rest[i] == "`" ? "`" : ""
        let close = open == "[[" ? "]]" : open
        guard !open.isEmpty, let end = rest[rest.index(i, offsetBy: open.count)...].range(of: close) else {
            plain(rest[...i]); rest = rest[rest.index(after: i)...]; continue
        }
        plain(rest[..<i])
        let inner = String(rest[rest.index(i, offsetBy: open.count)..<end.lowerBound])
        switch open {
        case "`": out = out + Text(inner).font(.system(.body, design: .monospaced).weight(.semibold)).foregroundColor(.accentColor)
        case "[[": out = out + Text(inner).font(.custom("DiafonSerif-Regular", size: 20))
        default: out = out + Text(inner).bold()
        }
        rest = rest[end.upperBound...]
    }
    plain(rest)
    return out
}

private func diafon(_ s: String, _ size: CGFloat) -> Text { Text(s).font(.custom("DiafonSerif-Regular", size: size)) }
private let isVowel: (LessonForm) -> Bool = { "aeiou".contains($0.f.prefix(1)) }

// MARK: the list

struct LearnView: View {
    @StateObject private var store = Lessons.shared

    var body: some View {
        NavigationStack {
            List {
                if let l = store.language {
                    Section {
                        Text(intro(l)).font(.subheadline).foregroundStyle(.secondary)
                        ProgressView(value: Double(store.steps.filter(store.isDone).count), total: Double(max(store.steps.count, 1)))
                    }
                    Section {
                        ForEach(Array(store.steps.enumerated()), id: \.element) { n, key in
                            NavigationLink(value: key) { row(n, key) }
                        }
                    }
                    Section {
                        if let next = store.next {
                            NavigationLink(value: next) { Text("Continue with \(Lessons.title[next] ?? next)").bold().foregroundColor(.accentColor) }
                        }
                        let seen = store.steps.filter(store.isDone).flatMap(store.items)
                        if !seen.isEmpty {
                            NavigationLink("Practise everything so far", value: Practice(title: "Everything so far", items: Array(seen.shuffled().prefix(20)), key: nil))
                        }
                    }
                }
            }
            .navigationTitle("Learn")
            .toolbar {
                Picker("Language", selection: $store.code) {
                    ForEach(store.codes, id: \.self) { Text(store.all[$0]?.name ?? $0).tag($0) }
                }
            }
            .navigationDestination(for: String.self) { LessonView(key: $0) }
            .navigationDestination(for: Practice.self) { p in
                PracticeView(title: p.title, items: p.items) { if let k = p.key { store.setDone(k) } }
            }
        }
    }

    private func intro(_ l: LessonLanguage) -> String {
        let n = store.steps.count
        return "\(n) steps cover the typing of \(l.name)." + (l.words ? " Each one adds a few letters and shows them in real words, with a practice for whoever wants it."
                                                               : " There are no example words for \(l.name) yet: the lessons show its letters.")
            + (l.review == "reviewed" ? "" : " Its sounds have not been reviewed yet and may change.")
    }

    @ViewBuilder private func row(_ n: Int, _ key: String) -> some View {
        let done = store.isDone(key), forms = store.lesson(key)?.forms ?? []
        HStack(spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(n + 1).circle")
                .font(.title3).foregroundStyle(done ? Color.green : key == store.next ? Color.accentColor : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(Lessons.title[key] ?? key).font(.body.weight(.semibold))
                if !forms.isEmpty {
                    diafon(forms.prefix(9).map(\.g).joined(separator: " ") + (forms.count > 9 ? " …" : ""), 18).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if !forms.isEmpty { Text("\(forms.count) letters").font(.caption).foregroundStyle(.secondary) }
        }
    }
}

/// A practice to open: its title, what to type, and the step it completes (none for a review).
struct Practice: Hashable { let title: String; let items: [DrillItem]; let key: String? }

// MARK: a lesson

struct LessonView: View {
    let key: String
    @ObservedObject private var store = Lessons.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let l = store.lesson(key), items = store.items(key)
        List {
            Section {
                ForEach(Array(paragraphs().enumerated()), id: \.offset) { _, p in rich(p) }
            }
            if let l {
                let v = l.forms.filter(isVowel), c = l.forms.filter { !isVowel($0) }
                if !v.isEmpty { Section("Vowels") { tiles(v) } }
                if !c.isEmpty { Section("Consonants") { tiles(c) } }
                if !l.words.isEmpty {
                    Section("In words") {
                        ForEach(l.words, id: \.self) { w in
                            HStack {
                                Text(w.w + (w.x.isEmpty ? "" : " \(w.x)")).frame(maxWidth: .infinity, alignment: .leading)
                                Text(w.t).font(.system(.callout, design: .monospaced).weight(.semibold)).foregroundColor(.accentColor)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                diafon(w.g, 20).frame(maxWidth: .infinity, alignment: .trailing)
                            }
                        }
                    }
                }
            }
            Section {
                // the practice is there for whoever wants it; a step is done when its reader says so
                if !items.isEmpty {
                    NavigationLink("Practise these", value: Practice(title: Lessons.title[key] ?? key, items: items, key: key))
                }
                Button(store.isDone(key) ? "Done" : "Mark as done") { store.setDone(key); dismiss() }
                    .bold().disabled(store.isDone(key))
            }
        }
        .navigationTitle(Lessons.title[key] ?? key)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tiles(_ forms: [LessonForm]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
            ForEach(forms, id: \.self) { f in
                VStack(spacing: 2) {
                    diafon(f.g, 26)
                    Text(f.f).font(.system(.caption, design: .monospaced).weight(.semibold)).foregroundColor(.accentColor)
                    Text(f.ipa.map { "/\($0)/" }.joined(separator: " ")).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 6)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))
            }
        }
    }

    /// What the step teaches, as the Input page says it (web/input.js, body).
    private func paragraphs() -> [String] {
        guard let lang = store.language else { return [] }
        let name = lang.name
        let l = store.lesson(key)
        let v = l?.forms.filter(isVowel) ?? [], c = l?.forms.filter { !isVowel($0) } ?? []
        var out: [String] = []
        switch key {
        case "letters":
            guard let l else { break }
            out.append("\(l.forms.count) of \(name)'s sounds are one plain letter, typed as it is. The table gives \(name)'s own reading of each, and a letter reads the same in every word.")
            let odd = l.forms.filter { !$0.ipa.contains($0.f) }
            if !odd.isEmpty { out.append("Watch \(odd.map { "`\($0.f)`" }.joined(separator: ", ")). In Diafon \(odd.count > 1 ? "they read" : "it reads") as shown below.") }
        case "long":
            out.append("A letter typed twice is the long one.")
            if let f = v.first { out.append("A long vowel is written with the acute: `\(f.f)` is [[\(f.g)]].") }
            if let f = c.first { out.append("A long consonant is written twice: `\(f.f)` is [[\(f.g)]].") }
            out.append("To keep two of the same letter apart, type `;` between them: `o;o` is [[\(Diafon.shared.render("o;o"))]].")
        case "op:y", "op:q", "op:w":
            if lang.lessons.first(where: { $0.key.hasPrefix("op:") })?.key == key {
                out.append("`y`, `q` and `w` are the three keys that are not letters of Diafon. Typed after a letter, they change it.")
            }
            let syl = c.filter { $0.k == "c" }, low = c.filter { $0.k != "c" }
            if key == "op:y" {
                if !c.isEmpty { out.append("After a consonant `y` adds the **anchor**, the comma-like stroke below the letter (above on g and p). It writes the soft sounds.") }
                if let f = v.first { out.append("After a vowel `y` adds the anchor too, and the vowel becomes its glide: `\(f.f)` is [[\(f.g)]].") }
            } else if key == "op:q" {
                if !low.isEmpty { out.append("After a consonant `q` adds the **dot** below the letter (above on g). It writes a neighbouring sound.") }
                if let f = syl.first { out.append("After r and l it adds the double dot above, for the letter that is a syllable's vowel: `\(f.f)` is [[\(f.g)]].") }
                if !v.isEmpty { out.append("After a vowel `q` adds the **dot below**, for the more open vowel.") }
            } else {
                if !c.isEmpty { out.append("After a consonant `w` adds the **double dot below**, for a sound of \(name) made with the tongue pulled back.") }
                if !v.isEmpty { out.append("After a vowel `w` adds the **double dot** above, which moves the vowel front or back. [[ü ö ä]] are front, [[ë ï]] are back, and [[ë]] is also the schwa.") }
                if v.contains(where: { $0.f.count > 1 && $0.f.prefix(1) == $0.f.dropFirst().prefix(1) }) { out.append("A long vowel takes the key after both letters: `oow` is [[\(Diafon.shared.render("oow"))]].") }
            }
        case "two":
            out.append("A few letters take two keys after them.")
            if c.contains(where: { $0.f.hasSuffix("qw") }) { out.append("After m and n `qw` adds the double dot above, for the nasal that is a syllable: `nqw` is [[\(Diafon.shared.render("nqw"))]].") }
            if v.contains(where: { $0.f.hasSuffix("wy") }) { out.append("After a vowel `wy` is the double dot and the anchor together: `uwy` is [[\(Diafon.shared.render("uwy"))]], the glide of [[ü]].") }
        case "seq":
            guard let l else { break }
            out.append("Some sounds are written with two letters in a row, each typed as itself.")
            let asp = l.forms.filter { $0.f.hasSuffix("h") }, nas = l.forms.filter { $0.f.hasSuffix("mq") }
            let dip = l.forms.filter { !$0.f.hasSuffix("h") && !$0.f.hasSuffix("mq") }
            if let a = asp.first { out.append("Aspiration is the letter followed by h: `\(a.f)` is [[\(a.g)]].") }
            if let n = nas.first { out.append("A nasal vowel is the vowel followed by the nasal letter [[ṃ]], typed `mq`: `\(n.f)` is [[\(n.g)]].") }
            if let d = dip.first { out.append("A diphthong is a vowel followed by a glide: `\(d.f)` is [[\(d.g)]].") }
            if store.code == "en", !dip.isEmpty { out.append("In Diafon [[\(Diafon.shared.render("nouy"))]] is English *no* and [[\(Diafon.shared.render("auyt"))]] is English *out*.") }
        case "tones":
            let ts = lang.tones.sorted { $0.key < $1.key }
            let ex = lang.lessons.flatMap(\.words).first { $0.t.last?.isNumber == true }
            out.append("\(name) has \(ts.count) tones. Type a tone as a digit after its syllable, and Diafon writes it as a small sign. The digits are "
                       + ts.map { "**\($0.key)** \($0.value)" }.joined(separator: ", ") + "." + (ex.map { " So `\($0.t)` is [[\($0.g)]]." } ?? ""))
            out.append("A doubled digit is the plain digit: `h22o` is [[\(Diafon.shared.render("h22o"))]].")
        case "caps":
            let w = lang.lessons.flatMap(\.words).first { $0.t.range(of: "^[a-z][yqw]", options: .regularExpression) != nil }
            let f = lang.lessons.flatMap(\.forms).first { $0.f.range(of: "^[b-df-hj-np-tvxz][yqw]+$", options: .regularExpression) != nil }
            out.append("A capital is the letter typed in upper case. The `y`, `q` and `w` after it work in either case. A long letter capitalises only its first letter. A mark that floats above g or p goes below on the capital.")
            if let t = w?.t ?? f?.f {
                let cap = t.prefix(1).uppercased() + t.dropFirst()
                out.append("`\(cap)` is [[\(Diafon.shared.render(cap))]].")
            }
            out.append("To type a plain y, q or w after a letter, type it twice: `cityy` is [[\(Diafon.shared.render("cityy"))]], `iraqq` is [[\(Diafon.shared.render("iraqq"))]], `noww` is [[\(Diafon.shared.render("noww"))]]. Where there is no letter before it, it is plain already: `you`, `quick`, `we`.")
        default: break
        }
        if let l, l.forms.contains(where: { $0.ipa.count > 1 }) {
            out.append("A letter shown with two sounds stands for one sound of \(name), said two ways.")
        }
        return out
    }
}

// MARK: the practice

struct PracticeView: View {
    let title: String
    let items: [DrillItem]
    let onDone: () -> Void
    @State private var at = 0
    @State private var typed = ""
    @State private var state: Answer = .open
    @State private var right = 0
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    enum Answer { case open, right, wrong, shown }

    private var item: DrillItem { items[min(at, items.count - 1)] }
    /// What the keys typed so far write. A Diafon keyboard has written it already.
    private var written: String { Diafon.shared.render(typed) }
    private var last: Bool { at + 1 >= items.count }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text(item.prompt).font(.system(size: 34, weight: .semibold))
                if !item.note.isEmpty { Text(item.note).foregroundStyle(.secondary) }
                Text(item.word == nil ? "Type the letter for this sound" : "Type this word in Diafon").font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.top, 24)
            VStack(spacing: 6) {
                TextField("type it", text: $typed)
                    .multilineTextAlignment(.center)
                    .font(.system(.title3, design: .monospaced).weight(.semibold))
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focused).submitLabel(state == .open || state == .wrong ? .done : .next)
                    .onSubmit(submit)
                    .onChange(of: typed) { _ in if state == .wrong { state = .open } }
                diafon(typed.isEmpty ? " " : written, 34)
            }
            .padding(14)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: 1.5))
            .padding(.horizontal, 24)
            message.font(.subheadline.weight(.semibold)).multilineTextAlignment(.center).padding(.horizontal, 24)
            HStack(spacing: 6) {
                ForEach(items.indices, id: \.self) { i in
                    Circle().fill(i < at ? Color.green : i == at ? Color.accentColor : Color.secondary.opacity(0.3)).frame(width: 7, height: 7)
                }
            }
            HStack(spacing: 12) {
                Button("Show") { state = .shown }.buttonStyle(.bordered).disabled(state == .right || state == .shown)
                Button(state == .right || state == .shown ? (last ? "Finish" : "Next") : "Check", action: submit).buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Text("\(at + 1) of \(items.count)").font(.subheadline).foregroundStyle(.secondary) }
        .onAppear { focused = true }
    }

    private var border: Color { state == .right ? .green : state == .wrong ? .red : Color.secondary.opacity(0.4) }

    @ViewBuilder private var message: some View {
        switch state {
        case .open: Text(" ")
        case .right: Text(last ? "Right. That was the last one." : "Right. Return for the next one.").foregroundColor(.green)
        case .wrong: (Text("That writes ") + diafon(written, 17) + Text(". Try again, or tap Show.")).foregroundColor(.red)
        case .shown: rich("It is `\(item.keys)`, written [[\(item.written)]].")
        }
    }

    /// Any keys that write the same letters are right; so is the word as a Diafon keyboard wrote it,
    /// in Diafon or (a language's keyboard) in its usual spelling.
    private func correct(_ got: String) -> Bool {
        written == item.written || got == item.written || (item.word.map { got.lowercased() == $0.lowercased() } ?? false)
    }

    private func submit() {
        if state == .right || state == .shown {
            if state == .right { right += 1 }
            if last {
                if right > 0 { onDone() }
                dismiss()
            } else {
                at += 1; typed = ""; state = .open; focused = true
            }
            return
        }
        let got = typed.trimmingCharacters(in: .whitespaces)
        guard !got.isEmpty else { return }
        state = correct(got) ? .right : .wrong
        focused = true
    }
}
