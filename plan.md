# Plan

Where Diafon stands and what is left to do. Version 2 of the alphabet is on
main since 2026-12-28 (docs/alphabet-spec.json, version 2.0.0-pre.1). What
was decided on the way is in the git history; this file states only the
present.

## The parts

- **The alphabet** (everything outside `input/`): the points, the marks, the
  languages and the mapping (data/), the reference in Python (scripts/), the
  fonts (fonts/), the site (docs/, diafon.io) and one machine-readable file,
  docs/alphabet-spec.json, whose vectors an implementation must reproduce.
  docs/assets/diafon-core.js is the same in JavaScript. It knows no keyboard
  (tests/test_no_input.py).
- **The typing** (`input/`): one profile, diafon-v2, every letter on a plain
  keyboard with three mark keys, y, q and w. Compiled (input/spec/diafon-v2.json)
  it carries its key table and its vectors; the engines in Python
  (input/engine) and JavaScript (input/web/diafon-keys.js) hold them. The
  typing reads the alphabet, never the other way.
- **The keyboards** (input/input_methods): iOS and macOS on diafon-v2 with a
  shared Swift core; Android asleep on an older typing. One keyboard each:
  what is typed is written in Diafon.
- **The site**: Diafon (the overview and the reference), Font (the fonts, the
  converter, the dictionaries), Input (the typing and its lessons).

## Order

macOS and iOS first, until both are right; then Android, Windows and Linux.

## Open work

| Part | What | State |
|---|---|---|
| Alphabet | Source checks: the Romanian soft consonants, Ukrainian ш | open |
| Alphabet | Native review of the language tables | open |
| Alphabet | Version 2.0.0: the spec frozen, tagged | open |
| Fonts | A short drawing for pairs run together (nk, ng), as ligatures; the text stays two letters | later |
| Site | Sound samples everywhere: the IPA first, words later | open |
| Site | Curated longer texts; loanwords worked out with care | open |
| Site | The home page's new concept | waits for the maintainer |
| Typing | Mandarin zh ch sh r take three and four keys: to be watched in use | open |
| iOS | The device pass (input/input_methods/ios/README.md), then the release | open |
| iOS | A person's own emoji words; English words restored as usually spelled | put off |
| macOS | Rebuild and install on diafon-v2; apps open at that moment may need a restart | open |
| Android | Rewrite on diafon-v2 | open |
| Windows, Linux | Input methods | not begun |

## Open decisions

- Under whose name the apps go to the App Store and the project is held: the
  maintainer as a person, or a company. The store asks for it at the first
  release; the same name would stand behind the licence and the Diafon name.
- Whether donations are taken, and through which service.

## Launch

Not begun. Different rooms get different posts, each with its own angle and
its own picture or clip: the script's communities, typography, engineering,
language learners, then one post per reviewed language. The surfaces a
visitor tries in the first minute are finished before any post.
