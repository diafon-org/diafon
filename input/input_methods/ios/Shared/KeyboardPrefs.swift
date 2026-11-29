// What the iOS keyboard adds to the shared settings (apple/Core/Prefs.swift):
// the base layout and how the tail is kept provisional. The keyboard has no
// settings panel: these stand at their defaults. What a keyboard writes is
// not a setting either: each language is a keyboard of its own in the system's
// list (Prefs.fixedOutput), and the system's globe switches between them.
// Without full access a keyboard cannot share a container with its app, so
// these live in the keyboard's own defaults and are set in its panel.
import Foundation

extension Prefs {
    private var defaults: UserDefaults { .standard }
    private func store(_ v: Any?, _ key: String) {
        defaults.set(v, forKey: key)
        NotificationCenter.default.post(name: Prefs.changed, object: nil)
    }

    /// The base layout (apple/Core/Layouts.swift), the first one by default.
    var layout: String {
        get { defaults.string(forKey: "layout").flatMap { c in Layouts.all.contains { $0.code == c } ? c : nil } ?? Layouts.all[0].code }
        set { store(newValue, "layout") }
    }

    /// How the tail stays provisional: plain text the keyboard rewrites (the default),
    /// or marked text (underlined, as the system's own keyboards compose). Contacts
    /// leaves marked text out of the context and drops it on Done (README, the text path).
    var tailMode: TailMode {
        get { defaults.string(forKey: "tailMode").flatMap(TailMode.init(rawValue:)) ?? .replace }
        set { store(newValue.rawValue, "tailMode") }
    }

    /// What a language's keyboard writes, short, for the space bar: the language's code.
    /// The Diafon keyboard's space bar is bare.
    func shortLabel() -> String { universal ? "" : language }

    /// Shift on at a sentence start, where the field asks for it; off by default.
    var autoCaps: Bool {
        get { defaults.object(forKey: "autoCaps") == nil ? false : defaults.bool(forKey: "autoCaps") }
        set { store(newValue, "autoCaps") }
    }
    /// Inside a word that has emoji the strip keeps the digits (for tones), the emoji one key
    /// away; off, the other way round. Set by that key, mid-word, so it tells no one: a
    /// settings change settles the tail.
    var stripDigits: Bool {
        get { defaults.bool(forKey: "stripDigits") }
        set { defaults.set(newValue, forKey: "stripDigits") }
    }
}
