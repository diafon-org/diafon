// The keyboard lives in a framework the app carries once (DiafonKit), and the
// keyboard in the system's list is a small target that links it: its
// Info.plist names this framework's KeyboardViewController as its class.

/// Named by the keyboard target, so the framework stays linked.
public func diafonKitLoaded() {}
