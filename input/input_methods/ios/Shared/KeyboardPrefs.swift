// What the iOS keyboard adds to the shared settings (apple/Core/Prefs.swift):
// the base layout and how the tail is kept provisional. The keyboard has no
// settings panel: these stand at their defaults. What the keyboard writes is
// not a setting either: it writes Diafon.
// Without full access a keyboard cannot share a container with its app, so
// these live in the keyboard's own defaults and are set in its panel.
import Foundation

extension Prefs {
    private var defaults: UserDefaults { .standard }
    private func store(_ v: Any?, _ key: String) {
        defaults.set(v, forKey: key)
        NotificationCenter.default.post(name: Prefs.changed, object: nil)
    }

    /// The base layout (apple/Core/Layouts.swift): QWERTY on every keyboard, with nothing to set.
    var layout: String { Layouts.all[0].code }

    /// How the tail stays provisional: plain text the keyboard rewrites (the default),
    /// or marked text (underlined, as the system's own keyboards compose). Contacts
    /// leaves marked text out of the context and drops it on Done (README, the text path).
    var tailMode: TailMode {
        get { defaults.string(forKey: "tailMode").flatMap(TailMode.init(rawValue:)) ?? .replace }
        set { store(newValue.rawValue, "tailMode") }
    }

    /// A y, q or w after a letter that does not take it writes itself (tw, the default); off,
    /// it writes nothing, and only the doubled one writes the letter (tww). Set from the row
    /// the logo key's hold opens.
    var plainUnused: Bool {
        get { defaults.object(forKey: "plainUnused") == nil ? true : defaults.bool(forKey: "plainUnused") }
        set { store(newValue, "plainUnused") }
    }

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
