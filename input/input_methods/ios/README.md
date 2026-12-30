# Diafon for iOS

A custom keyboard for iOS 16 and later, with the app that carries it. It shows
four rows: the strip on top, the 26 letters in QWERTY order in three rows,
and a bottom row of three keys: the Diafon logo, space and return. It
converts by the streaming rule and writes the result into whatever field has
focus. It carries no dictionary and no prediction, and needs no network and
no full access.

**Measures.** On a phone held upright the keys have the system keyboard's
own measures (iOS 26, taken from its Pinyin keyboard: `Metrics` in
Keyboard/KeyboardView.swift): their size and spacing, the room beside shift
and delete, and the bottom row of the system keyboard that has no emoji key,
the logo as wide as return. The top edge and the first row stand where the
system's do (measured on an iPhone 14, to the pixel). The system gives a
keyboard like this one 3⅓ points less at the bottom than its own bottom row
takes and cuts whatever reaches further, so the rows stand 52.9 points
apart, not 54, and the keys keep their height: the bottom row ends 3⅓ points
above the system's. Where the system leaves room above the keyboard (a
chat's message field), the strip's content is centred between the
keyboard's top edge and the first row; where it leaves none (a search
field), the content is centred in the strip.

**The strip** is the digit row between words. Inside a word that names
something in any of seven languages (English, Hungarian, Czech, Polish,
Finnish, Turkish, Swahili), its emoji take the digits' place, from the third
letter on:

- the word's own, those of the words it begins (`haqrt` ❤️, `haqr` ❤️,
  `doqg` 🐶), and failing both those of its longest stem (`kutyaqval` 🐶,
  `cqigaqt` 🐌);
- ordered by how well they fit (`offer` in ../apple/Core/Emoji.swift: the
  emoji's own name before a keyword before a word of a longer name; the
  whole word before one typed without accents before a word merely begun;
  the person's languages before the others), the most used first among
  equals; what fits much worse than the best is left out;
- everyday words the emoji names lack (`igen` 👍, `what` 🤔, `sorry` 🙏) are
  added by hand in data/emoji_words.yaml, Hungarian and English for now;
- a word typed as usually spelled finds its emoji too: read by the person's
  own spellings (accents may be left out: `sziv` ❤️), as an English word
  (the table carries its English words as spelled), and as a whole word of
  any other of the seven languages. A word that Diafon typing changes and
  then restores with a doubled key (`sorryy`) is read as it shows;
- a classic emoticon typed after a space (`:)` `:D` `<3`) offers its emoji,
  read from the keys themselves, not the field.

A tap puts the emoji in place of the word or the emoticon. The list it
was picked from then stays as it was, in its order, so taps repeat and mix
its emoji (🐶🐶🐶, 🤷😅🤷): through single spaces and the backspace, until two
spaces in a row (the second writes nothing), Return, or a letter or sign
typed. Next to an emoji with no such list, the strip offers that emoji
again. A word's emoji stay through the
space after it: a tap then keeps the word and writes the emoji after the
space (an emoticon's still takes its place); a second
space closes the offer and writes nothing more (so no full stop). While a
word's emoji show, a `123` key at the strip's end brings the digits back, so
a tone can be typed; the digits then stay, with the word's first emoji on
that key to switch back, and the side chosen last is kept. A number typed
before a word is not part of it: a picked emoji leaves it. On the signs the
strip is the digits alone; the emoji of a `:)` typed there show on the way
back to the letters. Select text in a language's spelling and the strip
offers to convert it to Diafon, the one target.

**Custom emoji triggers.** A word can be given emoji of its own, or a link (a GIF's
address, written as text: the app typed into shows it as it shows any link).
In any text, write the word and after it the emoji (from any keyboard, or
pasted) or the link, select both (`ezvan 🤷`), and the strip shows them with
a + key at its end that saves them. From then on the word offers them first,
typed as saved, as its Diafon keys write it, or without its accents; a link
shows on the strip as a short name (GIF, or its site). The list is in the
settings (hold the logo key), each word with a key that removes it. It is kept
in the keyboard's own storage, nothing is fetched, and nothing leaves the
phone (`../apple/Core/OwnWords.swift`).

The emoji table (data/emoji.json, 905 KB: every emoji but the skin tones and
gendered variants, 1,718, under 29,030 words, with 3,651 English spellings)
is the only word list the keyboard carries.

**State:** the keystroke logic is checked on a Mac. The app and the keyboard
build for iOS, and UI tests type on the keyboard in the simulator (iPhone
17, iOS 26.5); every case passes. It runs on an iPhone 14 in daily use; the
app-by-app pass below is not done.

## How an iOS keyboard works

iOS has no input-method layer; third-party text input is a **keyboard
extension**, a `UIInputViewController` the system loads into the app being
typed in. It gets:

- **its view**, the panel under the text (our strip, keys and settings),
- **`textDocumentProxy`**, a handle into the field: `insertText`,
  `deleteBackward`, `setMarkedText` / `unmarkText` (provisional text, iOS
  13+), `documentContextBeforeInput`, `selectedText`, and the field's
  `returnKeyType` and `autocapitalizationType`,
- **`textDidChange` / `selectionDidChange`**, when the field or the cursor
  changed, by us or by the person,
- **no hardware key events**: with a hardware keyboard attached, iOS
  bypasses extensions. Diafon on an iPad keyboard is not possible.

Extensions run under a tight memory limit (tens of megabytes), and without
**full access** a keyboard has no network and no storage shared with its
app. Diafon needs neither, so it does not ask, and the system shows no
warning when it is turned on. As a result, a setting made in the app could
not reach the keyboard: its one setting is made in the keyboard itself (hold
the logo key) and kept in the keyboard's own storage.

## The text path

`Shared/Session.swift` holds the streaming rule against a `TextSink`. It has
no UIKit dependency, so the whole keystroke logic is checked on a Mac. The
editor always shows the render of everything typed, and only the last
segment is provisional. There are two ways to keep that segment provisional,
because iOS apps honour marked text unevenly:

- **marked**: the tail is marked text. `insertText` replaces
  it with the settled head, which is final; then the new tail is marked.
  Text is never made final with `unmarkText`, except for an orphaned tail:
  in the simulator, a setMarkedText, unmarkText, setMarkedText sequence
  garbled the field (letters came out dropped and doubled).
- **replace** (the default): the tail is plain text the keyboard remembers. The next key
  deletes back only the graphemes that differ and types the rest.

The keyboard uses replace; marked stays in `Session`, checked on the Mac,
with nothing to switch it on. A changed field (`textDidChange`, `selectionDidChange`) keeps the
tail only if the text before the cursor still ends with it. Otherwise the
tail is left where it is, final (unmarked first, so the next key cannot
overwrite it).

**Simulator, the app's own field (SwiftUI TextField), 2026-10-02:** both
modes pass items 1 and 3 below and a capitals-and-tones case
(`Zo1 Tqw` → `Zoˉ T̤`). One `deleteBackward` takes `n̦` whole.

To check on a device, per app (Notes, Messages, Safari textarea and
contenteditable, Mail, WhatsApp, Telegram, a search field), in both modes:

1. `sy cq aq` streams to `ș c̣ á`; nothing is doubled or dropped.
2. Fast typing (overlapping taps) loses no letter and keeps the order: every
   key, the space bar too, writes when it is touched.
3. Backspace after `ny` + `a` leaves `n̦`; one more removes the whole `n̦`
   (one `deleteBackward` must take a letter with its combining mark).
4. Whether `documentContextBeforeInput` includes marked text. If it doesn't,
   marked mode settles a tail on every host callback, and that callback
   needs a different test.
5. Tapping elsewhere mid-segment leaves the tail where it was.
6. Return, the globe and dismissing the keyboard settle the tail.

Record the results here.

**Device, Contacts (new contact, a name field), marked mode,
2026-11-18** (a debug build's trace, `Trace` in KeyboardViewController):
`documentContextBeforeInput` leaves the marked text out (item 4 fails: after
`D` is marked the context still ends `Boronyák `), and Done saves the field
without the marked word: `Dóra` was lost. The keyboard gets no call before
the save, so nothing can settle it in time. Replace mode keeps
the tail as plain text, saved like any other: it is the default since.

## The keyboard, key by key

| Key | Does |
|---|---|
| letters, digits | `Session.type`: the head becomes final, the tail stays provisional; digits (on the strip) are tones |
| ⇧ | next letter capital; double tap locks; no capital at a sentence start |
| ⌫ | edits the tail first, then one grapheme of the field; repeats when held |
| logo | a tap: the signs (two pages in the system keyboard's order, `1/2` and `2/2`), the key lit; a tap again: the letters; press and slide to a sign: that sign, then the letters again; held still (0.6 s): the settings, a panel in the keyboard's place, the strip covered too (Keyboard/SettingsPanel.swift), closed with Done; one setting so far, whether a y, q or w after a letter that does not take it writes itself (`tw → tw`, the default) or nothing (`tw → t`, `tww → tw`) |
| space | bare; goes in when touched, as every key (a touch the system cancels has written its space already); after a sign, the letters come back; two spaces after a word: a full stop and a space |
| 🌐 | the system's keyboard list, where Diafon is one keyboard; shown only where the system has no switcher of its own (`needsInputModeSwitchKey`) |
| return | settles the tail, then a newline; labelled by the field's return key type |

Characters are sent on touch down. Touches between keys go
to the nearest key. Each key is an accessibility element (VoiceOver reads
it; the UI test taps it by its id, `key:s`, `key:space`, `key:delete`).

## Layout of this project

    project.yml                       the Xcode project as text (XcodeGen); Diafon.xcodeproj is generated
    Makefile                          check, data, icon, project, sim, uitest, open
    Shared/Session.swift              the streaming rule against a TextSink; no UIKit
    Shared/KeyboardPrefs.swift        what iOS adds to the shared settings: the tail mode, the one setting
    Keyboard/KeyboardViewController.swift  UIInputViewController: proxy ↔ Session, keys, strip, convert selection
    Keyboard/KeyboardView.swift       the keys, drawn in one view; touch down emits; the globe button
    Keyboard/StripView.swift          the digit row, or a word's emoji; with a selection, the key at its end that converts it
    Keyboard/SettingsPanel.swift      the settings, a panel in the keyboard's place
    Keyboard/Kit.swift                the symbol each keyboard target names, so DiafonKit stays linked
    Stub/Keyboard.swift               all the code of a keyboard target: it links DiafonKit
    Keyboard/Theme.swift              the palette (light and dark), operator tints
    App/DiafonApp.swift               the app's four tabs, and Setup: turning the keyboards on, a field to try them in
    App/Story.swift                   the Diafon tab: the alphabet in short, as the site's home page tells it, and a link to the site
    App/Learn.swift                   the Learn tab: the Input page's lessons (lessons.json), a language's sounds step by step; a step is done when its reader marks it, the practice (any keyboard can type it) is optional; what is done is kept on the phone
    App/Letters.swift                 the Letters tab: every letter with its keys; a tap shows its sounds and their languages
    App/Assets.xcassets               the icon (copied from docs/logo/png by `make icon`)
    check/SessionCheck.swift          the Mac check of Session, driven by tests/test_ios_session.py
    UITests/KeyboardTests.swift       the keyboard in a simulator: keys tapped by accessibility id, the field read back

The shared core is `../apple/Core` (Diafon, Prefs, Emoji, OwnWords), compiled
into the macOS input method as well; it runs the site's JavaScript.

## The keyboards

Diafon is one keyboard in the system's list, as on the Mac. It is added in
Settings (Add New Keyboard… → Diafon) and the system's globe switches to it;
it writes Diafon, and has no menu and no "off".

The keyboard itself, the shared core and the alphabet's files are in one
framework, DiafonKit, which the app carries once. The keyboard of the list is
a target with one line of code that links it (`Stub/Keyboard.swift`) and an
Info.plist that names DiafonKit's `KeyboardViewController` as its class.

The keyboard has one setting (hold the logo key): whether a y, q or w after
a letter that takes no such mark writes itself or nothing. Under it stands
the list of custom emoji triggers. The rest is fixed:
the QWERTY layout, tones written, no capital at a sentence start, the tail
as plain text rewritten in place.

## Build

    make check                         # Command Line Tools only: the core's vectors, Session, UIKit typecheck
    brew install xcodegen               # once
    make project TEAM=<your team id>    # Diafon.xcodeproj
    make sim                           # simulator build
    make uitest                        # type on the keyboard in a simulator
    make open                          # Xcode: pick a device, run the Diafon scheme

Running on your own device needs only a free Apple ID as the team, but the
build then has to be re-signed every 7 days. TestFlight and the App Store
need the Apple Developer Program.

Then on the device: Settings → General → Keyboard → Keyboards → Add New
Keyboard… → Diafon, and in a field pick it with the globe or the switcher.

## Not yet

- The device pass above, app by app.
- A Shortcuts action (App Intent) and a share-sheet action for converting text.
- Key previews on press; haptics (these need full access, so probably never).
- Release: privacy label (Data Not Collected), screenshots, the listing at
  about one dollar.
