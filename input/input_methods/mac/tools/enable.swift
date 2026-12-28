// Register the installed Diafon input method, enable its one input mode and
// select it; disable the old Diaphone source where present.
//   swift tools/enable.swift           (or: make enable)
import Carbon

let base = "org.diafon.inputmethod.Diafon"
func sources(_ id: String) -> [TISInputSource] {
    let props = [kTISPropertyInputSourceID as String: id] as CFDictionary
    return (TISCreateInputSourceList(props, true)?.takeRetainedValue() as? [TISInputSource]) ?? []
}
func id(_ s: TISInputSource) -> String {
    guard let p = TISGetInputSourceProperty(s, kTISPropertyInputSourceID) else { return "" }
    return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
}
// re-register the installed bundle, so the system reads its modes and drops a cached
// entry from an older Info.plist (a missing icon URL crashes the cursor badge in apps such as Teams)
let installed = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Input Methods/DiafonIM.app")
TISRegisterInputSource(installed as CFURL)
let all = ((TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource]) ?? []).filter { id($0).hasPrefix(base) }
print("registered: " + all.map(id).sorted().joined(separator: ", "))
guard let universal = sources(base + ".universal").first else {
    print("Diafon is not installed for this user (run make install first)"); exit(1)
}
for old in sources("org.diaphone.inputmethod.Diaphone") {
    TISDisableInputSource(old)
    print("old Diaphone input source disabled")
}
if let parent = sources(base).first { TISEnableInputSource(parent) }
TISEnableInputSource(universal)
TISSelectInputSource(universal)
print("Diafon enabled and selected")
