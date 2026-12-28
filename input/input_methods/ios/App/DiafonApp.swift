// The container app, four tabs: Diafon (the alphabet in short, Story.swift),
// Learn (the lessons, Learn.swift), Letters (every letter and its keys,
// Letters.swift) and Setup (turning the keyboard on, a field to try it in).
// A converter for long texts is on the site. The app holds no setting of the
// keyboard: without full access it shares no storage with it, and Diafon
// asks for none; the keyboard's one setting is in the keyboard itself.
import SwiftUI

@main
struct DiafonApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    var body: some View {
        TabView {
            StoryView().tabItem { Label("Diafon", systemImage: "character.book.closed") }
            LearnView().tabItem { Label("Learn", systemImage: "graduationcap") }
            LettersView().tabItem { Label("Letters", systemImage: "square.grid.3x3") }
            SetupView().tabItem { Label("Setup", systemImage: "keyboard") }
        }
        .tint(Color(red: 0x0E / 255, green: 0x7C / 255, blue: 0x86 / 255))
    }
}

struct SetupView: View {
    @State private var trial = ""
    var body: some View {
        NavigationStack {
            Form {
                Section("Turn it on, once") {
                    Text("1. Settings → General → Keyboard → Keyboards → Add New Keyboard… → Diafon.")
                    Text("2. In any text field, hold the globe (or the keyboard switcher below the keys) and pick Diafon.")
                    Text("Diafon does not ask for full access: no network, nothing stored.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                Section("Try it") {
                    TextField("type sy cy aq", text: $trial, axis: .vertical)
                        .font(.custom("DiafonSerif-Regular", size: 22, relativeTo: .title2))
                        .lineLimit(3...8)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .accessibilityIdentifier("trial")
                }
                Section {
                    Text("Diafon is one keyboard: what you type comes out in Diafon. Switch to it with the globe, as to any keyboard.")
                    Text("Select text in any spelling and the strip above the keys offers to convert it.")
                }
            }
            .navigationTitle("Setup")
        }
    }
}
