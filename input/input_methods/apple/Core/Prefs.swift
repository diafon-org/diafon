// The settings, shared in name and default with every Diafon input method
// (input_methods/README.md, Settings): language, tones, join, enabled.
import Foundation

final class Prefs {
    static let shared = Prefs()
    private let d = UserDefaults.standard
    static let changed = Notification.Name("diafon.prefs.changed")

    private func bool(_ key: String, _ def: Bool) -> Bool { d.object(forKey: key) == nil ? def : d.bool(forKey: key) }
    private func set(_ v: Any?, _ key: String) { d.set(v, forKey: key); NotificationCenter.default.post(name: Prefs.changed, object: nil) }

    /// Conversion on; off is a plain keyboard.
    var enabled: Bool { get { bool("enabled", true) } set { set(newValue, "enabled") } }
    /// What is written out: "script", Diafon. There is no other output: no keyboard writes a
    /// language's spelling. ("transport", the keys as typed, only serves the escape path.)
    var output: String {
        get { d.string(forKey: "output") == "transport" ? "transport" : "script" }
        set { set(newValue, "output") }
    }
    /// The person's language among those with a spelling: the one a text in usual spelling
    /// is read by first (detection's ties, a word's emoji).
    var language: String {
        get { d.string(forKey: "language").flatMap { Prefs.spelled($0) ? $0 : nil } ?? Prefs.defaultLanguage }
        set { set(newValue, "language") }
    }

    /// Off, or on again (iOS).
    func toggleOff() {
        if !enabled, output == "transport" { d.set("script", forKey: "output") }
        set(!enabled, "enabled")
    }
    /// Write tones: a digit after a syllable becomes its tone sign; off, tone digits are dropped.
    var tones: Bool { get { bool("tones", true) } set { set(newValue, "tones") } }
    /// Join a long consonant's two letters with a ZWJ (the Diafon fonts draw them
    /// fused); off, a plain double.
    var join: Bool { get { bool("join", false) } set { set(newValue, "join") } }

    /// What was typed, written in an output (the one in use by default).
    func renderer(_ out: String? = nil) -> (String) -> String {
        let out = out ?? output, tones = self.tones, join = self.join
        return { Diafon.shared.render($0, output: out, tones: tones, join: join) }
    }

    /// The same for a text already in Diafon letters (a sample).
    func writer(_ out: String? = nil) -> (String) -> String {
        let out = out ?? output, tones = self.tones, join = self.join
        return { Diafon.shared.convert($0, "script", out, tones: tones, join: join) }
    }

    /// The streaming rule: (what is final, the keys still open).
    func stream(_ buffer: String) -> (String, String) {
        Diafon.shared.stream(buffer, output: output, tones: tones, join: join)
    }

    /// The languages with a spelling the apps read (a text in it converts to Diafon), in the
    /// order every screen lists them: (code, name). The input methods carry no dictionary, so
    /// a language whose spelling is one (English) is not among them.
    static let languages: [(String, String)] = Diafon.shared.stageOrder.compactMap { code in
        Diafon.shared.stages[code].flatMap { $0.lexical ? nil : (code, $0.name) }
    }
    /// A language with letters of its own.
    static func spelled(_ code: String) -> Bool { Diafon.shared.stages[code].map { !$0.lexical } ?? false }

    /// The person's own sources, for detection's ties: Diafon, the person's language, the
    /// system's languages.
    var preferredSources: [String] {
        var out: [String] = []
        if enabled { out.append(output) }
        out.append("stage:" + language)
        for l in Locale.preferredLanguages {
            let c = String(l.prefix(2)).lowercased()
            if Prefs.spelled(c) { out.append("stage:" + c) }
        }
        var seen = Set<String>()
        return out.filter { seen.insert($0).inserted }
    }

    /// The first system language that has a spelling, else the first spelling.
    static let defaultLanguage: String = {
        for l in Locale.preferredLanguages {
            let code = String(l.prefix(2)).lowercased()
            if Prefs.spelled(code) { return code }
        }
        return languages.first?.0 ?? "hu"
    }()
}
