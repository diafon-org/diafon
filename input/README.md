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
`y`, `w` and `q`, the letters the alphabet leaves out. An operator marks the
letter before it, and each letter has one key sequence. It writes every
language of the alphabet in full.

| Keys | Mark | Consonant | Vowel |
|---|---|---|---|
| `y` | anchor | `sy` ș, `ny` n̦ | its glide: `uy` u̦, `ay` a̦ |
| `w` | double dot above | on r l m n: `rw` r̈, `nw` n̈ | `uw` ü, `ow` ö |
| `q` | dot; on a vowel the acute | `sq` ṣ, `tq` ṭ, `nq` ṇ | long: `aq` á, `owq` ő |
| `qw` | double dot below | `tqw` t̤, `sqw` s̤, `nqw` n̤ | |
| `qy`, `qw` | dot below a vowel | | `eqy` ẹ, long `eqw` ẹ́ |

- The letter ʼ is `hq`; the apostrophe key is the plain apostrophe.
- A doubled consonant is the long one, and a mark below applies to both:
  `nny` n̦n̦, `ttqw` t̤t̤. The double dot above takes the last letter only:
  `rrw` rr̈. Three of the same consonant and a mark below are two letters,
  the mark on the last: `tttq` tṭ.
- A vowel is not doubled into one letter: `aa` aa, `aay` aa̦, `oow` oö.
  The long glide is the glide twice, `uyuy`.
- A nasal vowel is the vowel and `mq`: `bomq` boṃ.
- An operator the letter does not take is its own letter (`tw`, `bq`, `rq`,
  `ey`), and so is one with nothing to apply to: you, quick, we. A doubled
  operator after a letter that takes it is the plain letter: `cityy` city.
- A digit after a letter is its tone: `ni3 kqauy3` niˇ ḳau̦ˇ. Doubled, it
  is the plain digit: `h22o` h2o. Two digits are a number, as typed: `M61` M61.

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
