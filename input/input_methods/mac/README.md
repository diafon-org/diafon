# Diafon for macOS

An input method for macOS 13 and later. Pick it in the input menu and type
the input form in any app; it converts as you type, by the streaming rule:
every letter is in the text the moment it is typed, and a key that changes
the letter before it rewrites it in place. No compose step, nothing
underlined, and no network.

## Build and install (the Command Line Tools are enough, no Xcode)

    make check     # replay the vectors through the shared core (tests/test_apple.py)
    make install   # build, ad-hoc sign, copy to ~/Library/Input Methods

Then, once: **System Settings → Keyboard → Input Sources → Edit… → +** →
search **Diafon** (listed under English) → Add; or `make enable`, which
enables and selects it from the command line (and disables the old
Diaphone input source if that is still installed). Pick it from the input menu
in the menu bar and type `sy cq aa`: it streams out as `ș c̣ á`.

## What it does

- **Streaming conversion.** Letters, digits, space and punctuation go through
  the streaming rule (`Diafon.stream`): everything before the last letter is
  final, and the last letter can still change with the next key; in a
  language's spelling the whole word being typed can. This tail is written
  into the app as ordinary text and rewritten in place (`sy`: s, then ș
  over it), so the app's own autocompletion, search and spell check see the
  word as it grows. Before rewriting, the tail is read back from before the
  caret; if it is not there (the caret was moved), what was typed is final.
  An app may answer from a copy of its text that is a moment behind (Chromium,
  so Chrome and every Electron app: a rewrite reaches the copy only when the
  page reports back): for a second after a rewrite, the tail as it stood before
  it is taken for the app being behind, and the tail is where it was written.
  Without this a quick second `y` of `cityy` found t where ț stood and wrote
  cițy.
  An app that cannot give its text back (Terminal, iTerm, any found so
  while typing) gets the tail as underlined marked text, and
  `defaults write org.diafon.inputmethod.Diafon underline -bool true` does
  that everywhere. Backspace takes the last key off the tail first; Escape
  puts the tail in as typed; Return, Tab, arrows and any shortcut make the
  tail final and pass through.
- **Each output is a keyboard.** Diafon (the script) and one keyboard per
  language written by its letters (Diafon – Magyar, Diafon – Polski, …) are
  input modes of the one input method, so the system's own switching picks
  them: the input menu, the Globe key, ⌃Space. Diafon is on from the start;
  a language becomes a keyboard when it is added in System Settings →
  Keyboard → Input Sources. The list is the system's; Diafon keeps none of its own
  (`Sources/Keyboards.swift` reads and changes the system's input sources).
  The controller writes what the selected keyboard says, checked each time a
  field is entered. There is no "off": for plain letters, switch to another
  keyboard.
- **The typing.** What the keys mean comes from the compiled profile
  (`../../spec/diafon-v2.json`): `y`, `q` and `w` mark the letter before them
  (`sy` ș, `cq` c̣, `sw` s̤), a doubled letter is long (`aa` á, `ssy` șș), a
  doubled `y`, `q` or `w` is the plain letter (`cityy` city), and a digit after a
  letter is its tone (`ni3 kqauy3`), doubled the plain digit (`h22o`), two digits a number as typed (`M61`). `;` after a letter
  closes it and writes nothing (`sato;oja` satooja); the apostrophe key is the letter ʼ.
- **No dictionaries.** The input method carries no word list. A language
  is offered when its spelling is written by its letters alone; English,
  whose spelling is a dictionary, is not, and comes out in the script.
  Mandarin's pinyin is a table of syllables, not a dictionary, and is a
  keyboard (Diafon – Pinyin): `ni3 kqaw3` writes nǐ hǎo. The characters
  are not carried. Hungarian is written by its letters: every /j/ is j, and a loan is
  spelled as it sounds.
- **The status menu**, under the input source in the menu bar: Convert
  selection to Diafon and Convert selection…, and one thing to set, Emoji
  suggestions (below). Which languages are keyboards is the system's business (Input
  Sources), and so is where the letters sit (below). Flat by
  necessity: the menu is shown by a system process that returns only
  top-level clicks, so a submenu cannot be picked from.
- **Emoji suggestions**, off unless turned on in the status menu: while a
  word is typed, the emoji it names show in a small bar under it (the
  table and the lookup of the iOS keyboard: a word as typed for Diafon or
  as usually spelled, `kuța`, `kutya`, `what`; the Diafon keyboard prefers
  no language, a language's keyboard its own). From the third letter on;
  the best fitting come first and the weak hits are left out (how the
  word names the emoji, how it was found, whose word it is: `offer` in
  Emoji.swift), so `viz` shows 💧 and not what another language's longer
  word names; everyday words find something too (`nagyon`, `gyere`,
  `always`), also with an ending (`penzt`, `minutes`). A word that
  found only look-alikes is offered nothing: the error list,
  data/emoji_not.yaml (`legyen` is not the fly). The bar
  changes nothing by itself. The down or the right arrow steps into it,
  the left and right arrows move, Return or the space puts the emoji in
  place of the word; a click picks too. Esc and the up and down arrows
  step out again. Outside it the up arrow or Esc puts the bar away for the
  word and does nothing else: the text stays, and so does the app's own
  list under the caret, which the next keys reach. Any other key types
  on. With the bar showing, the down, right and up arrows and Esc are the
  bar's and do not reach the app. No bar where the tail is underlined
  marked text.
- **The letters' placement** follows the Mac's own keyboard: Diafon types on
  the plain layout (ABC, ABC – QWERTZ, ABC – AZERTY, Dvorak, Colemak) that
  places the 26 letters as the Latin layout used last does, so a Hungarian
  or German keyboard gives QWERTZ and a French one AZERTY, with the digits
  (the tones) unshifted on the top row. No setting.
- **Convert selection.** Text in any app, in a language's spelling: select
  it, then in the Diafon menu **Convert selection to Diafon** converts it in
  place, from the source detected in the text (your own languages preferred
  when the text reads in several); **Convert selection…** opens a window
  first: the source, detected and changeable, and a preview. Diafon is the
  one target: a text is never converted to a language's spelling, which
  holds what Diafon does not write (the Hungarian ly is j). A language's
  spelling is a keyboard to type in, where the writer chooses the letters. The same two are text Services, **Convert with Diafon** and
  **Convert with Diafon…**, in the selection's right-click menu under
  Services and in the app menu's Services submenu, which work with any
  input source selected; no key combination, those are taken or shadowed
  app by app (assign one under System Settings → Keyboard → Keyboard
  Shortcuts → Services if you want one).

## How to

1. Pick Diafon in the input menu (or ⌃Space). The letters sit where your
   own keyboard has them (QWERTY, QWERTZ, AZERTY, Dvorak, Colemak).
2. Type a letter, then `y`, `q` or `w` for its mark: `sy` → ș, `cq` → c̣,
   `aa` → á; the last sound stays underlined until the next key settles it.
3. Switch between Diafon and your language keyboards as between any
   keyboards; for plain letters, switch to another keyboard.
4. Text in a language's spelling: select it, then Diafon menu → Convert
   selection to Diafon (or right-click → Services → Convert with Diafon);
   the … variants let you set the source first.

## Layout of this project

    ../apple/Core/Diafon.swift         the alphabet and the typing: the site's JavaScript, run in JavaScriptCore
    ../apple/Core/diafon-glue.js       what the apps ask of it, as plain functions
    ../apple/Core/Prefs.swift          the settings (output, language, tones, join) and the renderer
    ../apple/Check/main.swift          stdin/stdout driver used by tests/test_apple.py
    Sources/DiafonInputController.swift  IMKInputController: keystrokes in, streaming rule, insertText / setMarkedText out; the status menu
    Sources/ConvertWindow.swift        the From / To window of Convert with Diafon…
    Sources/Hud.swift                  a small label shown for a moment (nothing selected to convert)
    Sources/EmojiBar.swift             the bar of a word's emoji (../apple/Core/Emoji.swift, data/emoji.json)
    Sources/Keyboards.swift            the keyboards: the system's input sources read, switched on and off, selected
    tools/modes.py                     the Info.plist with one input mode per output
    Sources/Services.swift             the text service
    Sources/main.swift                 IMKServer bootstrap, services registration
    Info.plist                         the input source, the services, the app icon (docs/logo/Diafon.icns) and
                                       the icons' keys
    tools/badge.swift                  the keyboards' icons, drawn whole (the system draws no frame around an input
                                       method's icon): a filled frame with the mark cut out for Diafon, the mark's two
                                       dots over its code for a language (HU, CS, PY); one colour, tinted by the system
    tools/enable.swift                 enable + select the input source (make enable)

The files in ../apple/Core are pure Swift with no AppKit dependency; that is
deliberate: they compile on their own, so the engine is verified against the
spec vectors before the app is built (`make app` runs the check first), and
the iOS keyboard (../ios) compiles the same files.

## A trace, for a report

    defaults write org.diafon.inputmethod.Diafon trace -bool true

writes every key and edit, with what the app said was before the caret, to
`~/Library/Caches/DiafonIM-trace.log` (the last 400 lines, code points for
anything not ASCII). It holds what was typed: turn it off again with
`defaults delete org.diafon.inputmethod.Diafon trace`.

## Known limits

- Ad-hoc signed: fine on this machine; distribution needs a Developer ID.
- A second entry in Input Sources (an old Diaphone, or Diafon twice) is a
  stale LaunchServices registration of a bundle built elsewhere. List them
  with `lsregister -dump | grep -E '^path:.*Dia[a-z]*IM'` and drop the
  extras with `lsregister -u <path>` (`lsregister` lives in
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/).
  `make install` already unregisters its own build copy.
- After `make install` or `make enable`, quit and reopen the apps that were
  running (or log out and in). Both register the input method again, and an
  app that was already running keeps its old list of input sources: when the
  cursor badge then lands on Diafon while keyboards are cycled, Apple's badge
  code looks Diafon up, gets nothing, and the app quits (Teams with exit code
  5 and no report, Notes with `CFRelease() called with NULL` in
  TextInputUIMacHelper). An app started after the install is not affected.
  Switching keyboards on and off in Input Sources registers nothing and is safe.
