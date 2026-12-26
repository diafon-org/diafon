#!/usr/bin/env python3
"""Diafon text of version 1 -> the same text in version 2 (v2.md).

Every letter is mapped in one pass, since several letters changed meaning
under the same shape. What moves:

  ș z̦ c̦ x̦   the hush, the anchor   -> ṣ ẓ c̣ x̣, the dot; where the sound is the
                                       back one (Polish sz, Russian ш, Mandarin
                                       sh) -> s̤ z̤ c̤ x̤; where it is the soft one
                                       (Japanese, Korean, Thai, Vietnamese,
                                       Russian ч) it stays
  ṣ ẓ c̣ x̣   the soft one, the dot  -> ș z̦ c̦ x̦, the anchor
  ḥ          the glottal stop       -> ʼ (a capital goes to the next letter)
  g̈          the ayn                -> a̦
  ḷ          the retroflex l        -> l̤
  ṛ          the tap                -> r
  r̈          Tamil's retroflex r    -> r̤ (elsewhere r̈ stays: the vocalic r)
  w, ẅ       the glides             -> u̦, ü̦

The hush depends on the language the text is in: give its code. Without one
the text is taken as a language with one hush, [ʃ] (English, Hungarian).

Usage: v1_to_v2.py [--lang code] "text"      (or the text on standard input)
"""
import sys
import unicodedata as ud

ANCHOR, ANCHOR_UP, DOT, DOT_UP, TWO, TWO_UP = '\u0326', '\u0313', '\u0323', '\u0307', '\u0324', '\u0308'

# what version 1's anchor on s z c x becomes, by language and letter: the dot (the hush [ʃ]) unless listed
BACK, SOFT = TWO, ANCHOR
HUSH = {
    'pl': dict.fromkeys('szcx', BACK),            # sz ż cz dż
    'zh': dict.fromkeys('szcx', BACK),            # sh r zh ch
    'ru': {'s': BACK, 'z': BACK, 'c': SOFT},      # ш ж; ч is the soft one
    'ta': {'s': BACK},                            # ஷ
    'ja': dict.fromkeys('szcx', SOFT),
    'ko': dict.fromkeys('szcx', SOFT),
    'th': dict.fromkeys('szcx', SOFT),
    'vi': dict.fromkeys('szcx', SOFT),
}


def clusters(text):
    """NFD text cut into a base character and the marks after it."""
    out = []
    for ch in ud.normalize('NFD', text):
        if ud.combining(ch) and out:
            out[-1][1].append(ch)
        else:
            out.append([ch, []])
    return out


def convert(text, lang=None):
    hush = HUSH.get(lang, {})
    out, lift = [], False                 # lift: the capital of a ʼ goes to the next letter
    for base, marks in clusters(text):
        low = base.lower()
        cap = base != low
        if lift and base.isalpha():
            base, cap, lift = base.upper(), True, False
        if low in 'szcx' and ANCHOR in marks:
            marks[marks.index(ANCHOR)] = hush.get(low, DOT)
        elif low in 'szcx' and DOT in marks:
            marks[marks.index(DOT)] = ANCHOR
        elif low == 'h' and DOT in marks:
            marks.remove(DOT)
            lift = cap
            base = 'ʼ'
        elif low == 'g' and (TWO_UP in marks or TWO in marks):
            marks = [m for m in marks if m not in (TWO_UP, TWO)] + [ANCHOR]
            base = 'A' if cap else 'a'
        elif low == 'l' and DOT in marks:
            marks[marks.index(DOT)] = TWO
        elif low == 'r' and DOT in marks:
            marks.remove(DOT)
        elif low == 'r' and TWO_UP in marks and lang == 'ta':
            marks[marks.index(TWO_UP)] = TWO
        elif low == 'w':
            base = 'U' if cap else 'u'
            marks = marks + [ANCHOR]
        out.append(base + ''.join(marks))
    return ud.normalize('NFC', ''.join(out))


if __name__ == '__main__':
    args = sys.argv[1:]
    lang = None
    if args[:1] == ['--lang']:
        lang, args = args[1], args[2:]
    print(convert(' '.join(args) if args else sys.stdin.read().rstrip('\n'), lang))
