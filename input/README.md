# Diafon input

**Ways of typing the Diafon alphabet.**

The alphabet (everything above this folder) is the points, their glyphs,
the languages, the spellings, the fonts. It knows no keyboard. This folder
is the other half: input profiles (what keys produce which points), the
engine that reads them, and the input methods for each platform. It owns no
sound decision: every target of every key is a point of the alphabet.

Until 2026-11-23 this was a repository of its own, diafon-org/diafon-input;
its history came along.

## Layout

```
profiles/          the input profiles, as data: diafon-v2.yaml (diafon-v1: alphabet 1, kept)
spec/              the compiled profiles, with their vectors
engine/            the Python reference: alphabet.py (the script, from the
                   alphabet's spec), profile.py (compile), engine.py (segment,
                   letters, stream)
input_methods/     macOS and iOS on diafon-v2, with the core they share; Android asleep (see below)
legacy/            the typing from before the split and everything built on its
                   key strings; kept, not built
web/               the site's Input page: the typing in JavaScript, the
                   try-out and the lessons (docs/input links here)
scripts/           compile_profile.py, gen_lessons.py, gen_page.py, gen_apple.py,
                   gen_emoji.py, build.sh
tests/             the profiles, the JavaScript, the lessons, the Apple core,
                   the iOS keystroke logic
```

## The typing: diafon-v2

Every letter of the alphabet on a plain keyboard, with three operator keys:
`y`, `q` and `w`, the letters the alphabet leaves out. The apostrophe key
is the letter ʼ. It writes every language of the alphabet in full.

| | `y` | `q` | `w` |
|---|---|---|---|
| consonant | anchor: `sy` ș | dot: `sq` ṣ | double dot below: `sw` s̤ |
| vowel | anchor, its glide: `uy` u̦ | dot below: `eq` ẹ | double dot above: `uw` ü |

- A doubled letter is the long one, a vowel too: `aa` á, `ss` ss. An
  operator after it applies to both: `oow` ő, `ssy` șș. The anchor on a
  doubled vowel takes the second letter only: `saayala` saa̦ala; the long
  glide is the glide twice, `uyuy`.
- The double dot above a consonant: `q` on r and l (`rq` r̈, `lq` l̈), `qw`
  on m and n (`mqw` m̈, `nqw` n̈), where `nq` is ṇ and `mq` is ṃ.
- A nasal vowel is the vowel and `mq`: `bomq` boṃ.
- A doubled operator is the plain letter: `cityy` city, `tqq` tq. An
  operator with nothing to apply to, or one the letter does not take, is
  plain too: you, quick, we.
- A digit after a letter is its tone: `ni3 kqauy3` niˇ ḳau̦ˇ. Doubled, it
  is the plain digit: `h22o` h2o. Two digits are a number, as typed: `M61` M61.
- The separator key `;` after a letter closes it and writes nothing when a
  letter, an operator or a digit follows: `sato;oja` satooja, `ni;3` ni3,
  `s;y` sy. Before anything else it is the semicolon.

The profile is data (`profiles/diafon-v2.yaml`); compiled
(`spec/diafon-v2.json`) it carries its key table, the languages it writes
and its vectors, which a port must reproduce. `diafon-v1`, the typing of
alphabet 1, stays as it was released and is not built any more.

## The input methods

The Mac input method and the iOS keyboard type `diafon-v2`. They port
nothing: they run the site's own JavaScript, `docs/assets/diafon-core.js`
(the alphabet) and `web/diafon-keys.js` (the typing), in JavaScriptCore, on
the alphabet's spec and the compiled profile
(`input_methods/apple/Core/Diafon.swift`). A change to the alphabet reaches
them with the next build, and `tests/test_apple.py` replays the vectors
through the Swift side.

## What is asleep

The typing Diafon had before the split, `universal-v1` (twenty base letters,
five operators), and the first two-operator table, `minimal-hu-v1`, are in
`legacy/` with their generators, tests and frozen data. The Android input
method still holds its text in `universal-v1` key strings and carries the
alphabet as it was when it was last generated; it is due the same rewrite.

## The alphabet

The dependency runs one way. The engine and the ports read the published
`docs/alphabet-spec.json` and nothing else of the alphabet; the apps bundle
its fonts and its mark from `fonts/` and `docs/logo/`. The generators of the
lessons also use the alphabet's Python reference (`scripts/alphabet_ref.py`).
Nothing of the alphabet reads this folder.

## Build and test

```
sh input/scripts/build.sh               # compile the profile, build the page, test
```

## How it is made

As Diafon is: the maintainer designs it, makes the decisions and reviews
the results; most of the code is written with Claude (Anthropic) through
Claude Code, and checked by the project's tests. Commits are made under the
project's name.

## Licence

As the rest of the repository: see the README one folder up.
