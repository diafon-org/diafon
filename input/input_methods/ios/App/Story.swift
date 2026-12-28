// The Diafon tab: the alphabet in short, as the site's home page tells it
// (docs/index.md), with a link to the site for the rest.
import SwiftUI

private func dia(_ s: String, _ size: CGFloat = 20) -> Text { Text(s).font(.custom("DiafonSerif-Regular", size: size)) }

struct StoryView: View {
    /// One sound in four spellings, as the home page opens (scripts/gen_site.py).
    private let chocolate = [("Czech", "čokoláda", "c̣okoláda"), ("Turkish", "çikolata", "c̣ikolata"),
                             ("Swahili", "chokoleti", "c̣okoleti"), ("English", "chocolate", "c̣óklët")]
    private let odd = [("c", "/t͡s/", "Czech cena", "cena"), ("x", "/d͡z/", "Polish dzwon", "xvon"),
                       ("j", "/j/", "English yes", "jes"), ("ʼ", "/ʔ/", "Arabic Qurʼān", "K̤urʼán")]
    private let dotted = [("s", "/s/", "ṣ", "/ʃ/"), ("z", "/z/", "ẓ", "/ʒ/"), ("c", "/t͡s/", "c̣", "/t͡ʃ/"), ("x", "/d͡z/", "x̣", "/d͡ʒ/")]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        dia("Diafon", 40)
                        Text("One alphabet for the sounds of many languages.").font(.title3)
                    }
                    .padding(.vertical, 6)
                }
                Section {
                    rich("One sound, /t͡ʃ/, has four spellings here. Diafon always writes it [[c̣]].")
                    ForEach(chocolate, id: \.0) { lang, usual, diafon in
                        HStack {
                            Text(lang).foregroundStyle(.secondary).frame(width: 76, alignment: .leading)
                            Text(usual).frame(maxWidth: .infinity, alignment: .leading)
                            dia(diafon).frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                }
                Section {
                    point("One sound, one letter", "A sound has the same letter in every language that has it.")
                    point("To and from usual spelling", "A text converts between Diafon and the usual spelling of each supported language, Pinyin included.")
                    point("Ordinary text", "Diafon is plain Unicode, Latin letters with standard marks. Any app, file or message can carry it.")
                }
                Section("The letters") {
                    rich("Diafon has twenty-four letters: twenty-three of the Latin ones, without q, w and y, and [[ʼ]]. Five are vowels, a e i o u, and nineteen are consonants. Each letter stands for one sound.")
                    Text("Most consonants sound as they do in English. Four do not.")
                    ForEach(odd, id: \.0) { letter, sound, example, written in
                        HStack {
                            dia(letter, 24).frame(width: 30, alignment: .leading)
                            Text(sound).foregroundStyle(.secondary).frame(width: 60, alignment: .leading)
                            Text(example).frame(maxWidth: .infinity, alignment: .leading)
                            dia(written)
                        }
                    }
                }
                Section("The marks") {
                    Text("A mark on a letter changes its sound. The same mark changes every letter in the same way, so a letter you have not met can still be read.")
                    rich("Take the dot below. [[s]] is /s/ and [[ṣ]] is /ʃ/. The dot does the same to z, c and x.")
                    HStack(spacing: 8) {
                        ForEach(dotted, id: \.0) { plain, ps, marked, ms in
                            VStack(spacing: 2) {
                                dia(plain, 24); Text(ps).font(.caption).foregroundStyle(.secondary)
                                Image(systemName: "arrow.down").font(.caption2).foregroundStyle(.secondary)
                                dia(marked, 24); Text(ms).font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 4)
                    Text("There are three marks for consonants and three for vowels. A consonant takes one mark. A vowel takes at most one above and one below.")
                }
                Section("Length and tones") {
                    rich("A long vowel takes the acute, [[á]]. A long consonant is written twice, [[tt]], in every language: Italian [[mamma]].")
                    rich("A tone is written with a sign after its syllable, and a sign means the same tone in every language: [[maˉ maˊ maˇ maˋ]].")
                }
                Section("In a few languages") {
                    ForEach(Prefs.languages, id: \.0) { code, name in
                        if let st = Diafon.shared.stages[code], !st.sample.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name).font(.caption).foregroundStyle(.secondary)
                                dia(st.sample, 21)
                                Text(Diafon.shared.convert(st.sample, "script", "stage:" + code)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    Link("Everything else is at diafon.io", destination: URL(string: "https://diafon.io")!)
                    Text("The site has every sound of every language, the spelling rules, a converter for long texts and the fonts.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Diafon")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func point(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.body.weight(.semibold))
            Text(text).foregroundStyle(.secondary)
        }
    }
}
