# Input methods

How the typing reaches a text field on each platform.

- `apple/Core` is what the Mac and iOS share. `Diafon.swift` runs the site's
  JavaScript (the alphabet, `docs/assets/diafon-core.js`; the typing,
  `web/diafon-keys.js`) in JavaScriptCore, through `diafon-glue.js`.
  `Prefs.swift` holds the settings, `Emoji.swift` the word-to-emoji choices, `OwnWords.swift` the person's own
  words and what they offer.
  `scripts/gen_apple.py` puts the files
  the apps bundle in `apple/Resources` (made by the builds, not committed).
- `mac` is the macOS input method, `ios` the iOS keyboard and its app; each
  has its own README.

## The machine

1. **The keys.** What was typed is cut by the profile's key table
   (`profiles/diafon-v2.yaml`): a letter, then y, q and w for its marks, a
   doubled consonant for the long one, a digit for a tone. Anything else
   passes through as typed.
2. **The streaming rule.** After every key the text is cut again.
   Everything before the last letter is final and goes into the editor. The
   last letter may still change (a mark, a doubling or a tone could follow),
   so it stays provisional, shown as composing text; a run of one consonant
   stays provisional whole (`tttq` is t and ṭ). A space or a punctuation
   mark is final at once.
3. **One output.** What is typed is written in Diafon. No keyboard writes a
   language's spelling: there is one keyboard in the system's list, on the
   Mac and on iOS.
4. **Settings.** One on each platform: on iOS, whether a y, q or w after a
   letter that takes no such mark writes itself or nothing (the keyboard's
   panel); on the Mac, emoji suggestions (the status menu). The shared core
   also knows `tones` (a tone digit writes its tone sign) and `join` (a long
   consonant's two letters joined, which the Diafon fonts draw fused); both
   stand at their defaults, tones written and no join. Nothing turns Diafon
   off: the plain letters are another keyboard.

The input methods carry no dictionary. A text in a language's spelling
converts to Diafon where the spelling is written by its letters alone;
English is not. Mandarin's pinyin is no dictionary but a table of some 400
syllables made by rule (12 KB, lexicons.json), so pinyin converts too. The
characters are not carried.

## Checks

    python3 tests/test_apple.py          # the vectors through the Swift core
    python3 tests/test_ios_session.py    # the iOS keystroke logic; a UIKit typecheck
    make -C input_methods/ios uitest     # the keyboard typed on in a simulator
