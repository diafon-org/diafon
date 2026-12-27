// The Letters tab: every letter of the typing with its keys, in the order of
// the Input page's table (the letters alone, then by the keys after them); a
// tap shows the sounds it writes and the languages that have them. Read from
// the files the keyboards use: typing.json (the keys) and alphabet.json (the
// points and their readings); the languages' names from the lessons.
import SwiftUI

struct LetterKey: Identifiable, Hashable {
    let id: String              // the keys that type it
    let glyph: String, capital: String, long: String?
    let vowel: Bool, isLong: Bool
    let readings: [(String, [String])]      // a sound, the languages that have it

    static func == (a: LetterKey, b: LetterKey) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

final class LetterTable {
    static let shared = LetterTable()
    /// Consonants and vowels, each as rows by the keys after the letter: ("", [...]), ("y", [...]), …
    private(set) var consonants: [(String, [LetterKey])] = []
    private(set) var vowels: [(String, [LetterKey])] = []

    private init() {
        func json(_ name: String) -> [String: Any] {
            Diafon.resource(name).flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        }
        let typing = json("typing.json"), spec = json("alphabet.json")
        let keys = typing["keys"] as? [String: [String: Any]] ?? [:]
        let letters = (spec["script"] as? [String: Any])?["letters"] as? [String: [String]] ?? [:]
        let cons = letters["consonants"] ?? [], vows = letters["vowels"] ?? []
        var points: [String: [String: [String]]] = [:]
        for p in spec["points"] as? [[String: Any]] ?? [] {
            if let id = p["id"] as? String { points[id] = p["readings"] as? [String: [String]] ?? [:] }
        }
        var rows: [Bool: [String: [LetterKey]]] = [true: [:], false: [:]]
        for (k, v) in keys where v["alias"] as? Bool != true {
            let w = v["writes"] as? [String: String] ?? [:], long = v["long"] as? Bool ?? false
            let letter = String(k.prefix(1)), isVowel = vows.contains(letter)
            let point = (v["point"] as? String).map { long ? $0 + "ː" : $0 }
            let reads = (point.flatMap { points[$0] } ?? [:]).sorted { $0.value.count > $1.value.count }.map { ($0.key, $0.value.sorted()) }
            let key = LetterKey(id: k, glyph: (long ? w["long"] : w["glyph"]) ?? k, capital: (long ? w["long_capital"] : w["capital"]) ?? "",
                                long: long || isVowel ? nil : w["long"], vowel: isVowel, isLong: long, readings: reads)
            rows[isVowel]![String(k.dropFirst()), default: []].append(key)
        }
        let order = ["", "y", "w", "q", "qw", "wq", "qy", "wy"]
        func sorted(_ d: [String: [LetterKey]], _ by: [String]) -> [(String, [LetterKey])] {
            d.keys.sorted { (order.firstIndex(of: $0) ?? 99, $0) < (order.firstIndex(of: $1) ?? 99, $1) }.map { op in
                (op, d[op]!.sorted { (by.firstIndex(of: String($0.id.prefix(1))) ?? 99) < (by.firstIndex(of: String($1.id.prefix(1))) ?? 99) })
            }
        }
        consonants = sorted(rows[false]!, cons)
        vowels = sorted(rows[true]!, vows)
    }
}

struct LettersView: View {
    private let table = LetterTable.shared
    @State private var picked: LetterKey?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    rich("Every letter with the keys that type it. `y`, `q` and `w` are not letters: typed after a letter, they put its mark on. Tap a letter for its sounds.")
                }
                group("Consonants", table.consonants)
                group("Vowels", table.vowels)
            }
            .navigationTitle("Letters")
            .sheet(item: $picked) { LetterDetail(key: $0).presentationDetents([.medium, .large]) }
        }
    }

    @ViewBuilder private func group(_ title: String, _ rows: [(String, [LetterKey])]) -> some View {
        ForEach(rows, id: \.0) { op, keys in
            Section(op.isEmpty ? "\(title), typed alone" : "\(title), then \(op)") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(keys) { k in
                        Button { picked = k } label: {
                            VStack(spacing: 2) {
                                Text(k.glyph).font(.custom("DiafonSerif-Regular", size: 26)).foregroundColor(.primary)
                                Text(k.id).font(.system(.caption, design: .monospaced).weight(.semibold))
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(k.readings.isEmpty ? 0.15 : 0.35)))
                            .opacity(k.readings.isEmpty ? 0.55 : 1)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(k.glyph), typed \(k.id)")
                    }
                }
            }
        }
    }
}

struct LetterDetail: View {
    let key: LetterKey
    private var names: [String: LessonLanguage] { Lessons.shared.all }

    var body: some View {
        List {
            Section {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text(key.glyph).font(.custom("DiafonSerif-Regular", size: 64))
                    if !key.capital.isEmpty { Text(key.capital).font(.custom("DiafonSerif-Regular", size: 40)).foregroundStyle(.secondary) }
                    Spacer()
                    Text(key.id).font(.system(.title2, design: .monospaced).weight(.semibold)).foregroundColor(.accentColor)
                }
                if let long = key.long {
                    // the double dot above takes the last letter only, so the long one is its keys twice (rwrw)
                    let upper = key.id.hasSuffix("w") && !key.id.hasSuffix("qw")
                    rich("Long, it is written twice: `\(upper ? key.id + key.id : key.id.prefix(1) + key.id)` is [[\(long)]].")
                } else if key.isLong {
                    Text("A long vowel.")
                }
            }
            if key.readings.isEmpty {
                Section { Text("No language Diafon covers writes a sound with this letter yet. It is drawn and typed by the same rules as the others.").foregroundStyle(.secondary) }
            } else {
                Section("Its sounds") {
                    ForEach(key.readings, id: \.0) { sound, codes in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("/\(sound)/").font(.custom("DiafonSerif-Regular", size: 22))
                            Text(codes.map { names[$0]?.name ?? $0 }.sorted().joined(separator: ", ")).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}
