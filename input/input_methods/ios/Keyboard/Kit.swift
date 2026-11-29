// The keyboard lives in a framework the app carries once (DiafonKit), and each
// keyboard in the system's list is a small target that links it: its
// Info.plist names what it writes (DiafonOutput) and this framework's
// KeyboardViewController as its class.

/// Named by each keyboard target, so the framework stays linked.
public func diafonKitLoaded() {}
