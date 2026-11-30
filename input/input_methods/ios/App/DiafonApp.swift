// The container app, four tabs: Diafon (the alphabet in short, Story.swift),
// Learn (the lessons, Learn.swift), Letters (every letter and its keys,
// Letters.swift) and Setup (turning the keyboards on, a field to try them in).
// A converter for long texts is on the site. The keyboards have no
// settings: what one writes is which keyboard it is. Without full access the
// app shares no storage with them, and Diafon asks for none.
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
                    Text("1. Settings → General → Keyboard → Keyboards → Add New Keyboard… → Diafon, and turn on Diafon and the languages you write.")
                    Text("2. In any text field, hold the globe (or the keyboard switcher below the keys) and pick Diafon or one of its languages.")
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
                    Text("Diafon and each language's spelling are keyboards of their own. Switch between them with the globe, as between any keyboards. A language's keyboard has its code on the space bar.")
                    Text("Select text in any spelling and the strip above the keys offers to convert it.")
                }
                Section("The keyboards: the same keys, each language's spelling") {
                    ForEach(Prefs.languages, id: \.0) { code, name in
                        if let st = Diafon.shared.stages[code], !st.sample.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(name) · \(code)").font(.caption).foregroundStyle(.secondary)
                                Text(Diafon.shared.keys(for: st.sample)).font(.system(.body, design: .monospaced))
                                Text(Diafon.shared.convert(st.sample, "script", "stage:" + code)).font(.custom("DiafonSerif-Regular", size: 19))
                            }
                        }
                    }
                }
            }
            .navigationTitle("Setup")
        }
    }
}
