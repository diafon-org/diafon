#!/usr/bin/env python3
"""Generate data/emoji.json: emoji as word choices, the way Mandarin
offers characters for a syllable. Type a word, and the emoji named by it are
offered; nothing is replaced unless one is picked.

  sources/emoji/annotations-<code>.json, derived-<code>.json
      CLDR emoji names and keywords per language (Unicode licence v3,
      https://github.com/unicode-org/cldr-json)
  sources/emoji/freq.txt
      the emoji by frequency of use, most used first (Unicode's emoji
      frequency page, https://home.unicode.org/emoji/emoji-frequency/)

Every keyword and name, and each word of a longer one (red heart: red, heart;
a word naming too many emoji is dropped there), is read into Diafon letters
by the language's own reading (English: the dictionary; the others: their
spelling). A Diafon word reads the same in every language, so the words of
all the languages share one table: kuța and dóg both find the dog. A word
typed in a language's usual letters is read into Diafon by the keyboard
(Emoji.swift, plain: the person's own spellings, also on the bare letters
alone, then the other languages of the table), so those need no spelled
keys. English has no reading by rule: the table's English words go with it
as spelled ("spell": what -> wat).

  data/emoji_words.yaml
      everyday words CLDR does not name an emoji by, per language, by hand;
      a word's emoji from there are offered before the others

  data/emoji_not.yaml
      the error list: words that found an emoji by mistake, per language, as
      typed without accents; a person who writes the language is offered none

The set is every emoji CLDR names (2026-12-01; skin tones and gendered
variants left to the system's picker): Unicode's 2019 frequency ranking with
gender variants merged into the neutral one (as Unicode itself counts them),
then ADD (the 2024-25 rankings' top emoji that 2019 could not rank, and hand
picks), then the rest in CLDR's order, then every country's flag.

  {"rank": [emoji, most used first, then ADD, the rest, the flags in CLDR order],
   "langs": [language codes; a language's bit is its place here],
   "spell": {English word as spelled: its Diafon word in "words"},
   "not": {language code: [words offered nothing, lower case, no accents]},
   "picked": {English word as spelled: [its own hand picks, indices into rank]},
   "words": {Diafon word, lower case, no tones: [index into rank * 1024 + how * 256 + bits, most used first]}}

A pair's bits say which languages name the emoji by the word (bit i: langs[i])
and whether it is a hand pick (bit 7, HAND). `how` says how well the word names
the emoji, the best of its languages: 3 a hand pick, 2 the emoji's own one-word
name (dog 🐕), 1 one of its keywords, 0 a word of a longer name or keyword (face
of dog face). The keyboard orders by it and drops the weak ones (Emoji.swift, offer). The keyboard offers the emoji of
its own language's words first, hand picks foremost, then the other
languages'; a word's own emoji, then from the third letter those of the words
it begins (Emoji.swift).

Usage: gen_emoji.py   (sources missing: the committed file is kept)
"""
import json
import os
import re
import sys
import unicodedata as ud

import yaml

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'scripts'))
import alphabet_ref           # noqa: E402  (puts the alphabet's scripts on the path)
import lexicon                # noqa: E402
import script                 # noqa: E402
import stages                 # noqa: E402

SRC = os.path.join(alphabet_ref.PATH, 'data', 'lexicon', 'sources', 'emoji')     # CLDR, beside the alphabet's other sources
OUT = os.path.join(ROOT, 'data', 'emoji.json')
EXTRA = os.path.join(ROOT, 'data', 'emoji_words.yaml')    # the hand picks
NOT = os.path.join(ROOT, 'data', 'emoji_not.yaml')        # the error list
LANGS = ['en', 'hu', 'cs', 'pl', 'fi', 'tr', 'sw']       # at most 7: a pair's low bits, the 8th is HAND
HAND = 128
# the 2024-25 rankings' top emoji newer than 2019's (Gboard 2025, Meltwater 2024,
# Brandwatch 2025, NYT), then hand picks
ADD = ['🥰', '🫰', '🗿', '🐌']
PER_KEY = 12            # emoji per word and language, most used first
CROWD = 30              # a word of longer names naming more emoji than this is too vague
# English words of longer names that say nothing of the emoji: not found as spelled
SMALL = {'a', 'an', 'and', 'as', 'at', 'by', 'for', 'from', 'in', 'is', 'of', 'on', 'or', 'the', 'to', 'with'}
WORD = re.compile(r"^[^\W\d_]+$")
TONE = re.compile('[\U0001F3FB-\U0001F3FF]')       # skin tones: left to the system's own picker


def bare(e):
    return e.replace('\ufe0f', '')


def is_emoji(e):
    """A pictograph, not one of the symbols CLDR also names (braces, arrows, math)."""
    if TONE.search(e):
        return False
    # the watches and hourglasses (⌚ ⏰ ⏳) and the stars and circles (⭐ ⭕) lie outside the main blocks
    return '\ufe0f' in e or any(0x1F000 <= ord(c) <= 0x1FAFF or 0x2600 <= ord(c) <= 0x27BF
                                or 0x231A <= ord(c) <= 0x23FF or 0x2B00 <= ord(c) <= 0x2BFF for c in e)


def names(code):
    """-> {emoji without variation selectors: ([whole one-word names and keywords], [words of longer ones], [the one-word names])}"""
    out = {}
    for f in (f'annotations-{code}.json', f'derived-{code}.json'):
        d = json.load(open(os.path.join(SRC, f), encoding='utf-8'))
        table = d.get('annotations', d.get('annotationsDerived', {}))
        table = table.get('annotations', table)
        for e, a in table.items():
            whole, parts, own = out.setdefault(bare(e), ([], [], []))
            for w in a.get('default', []) + a.get('tts', []):
                w = ud.normalize('NFC', w.strip().lower())
                if WORD.match(w):
                    if len(w) > 1 and w not in whole:
                        whole.append(w)
                    if len(w) > 1 and w in [ud.normalize('NFC', x.strip().lower()) for x in a.get('tts', [])] and w not in own:
                        own.append(w)
                    continue
                for p in re.split(r"[\s\-:,.()’'“”]+", w):
                    if len(p) > 2 and WORD.match(p) and p not in parts:
                        parts.append(p)
    return out


def neutral(e, known):
    """A gendered emoji -> its neutral one where CLDR has it (🤷‍♀️ → 🤷, 👩‍⚕️ → 🧑‍⚕️)."""
    n = re.sub('\u200d[\u2640\u2642]', '', e)
    if '\u200d' in n and n[0] in '👨👩':
        n = '🧑' + n[1:]
    return n if n in known else e


def is_flag(e):
    return any(0x1F1E6 <= ord(c) <= 0x1F1FF for c in e) or '\U000E0067' in e


def order():
    """The set, most used first: freq.txt (gender merged), ADD, the rest of CLDR, the flags."""
    known = []
    for f in ('annotations-en.json', 'derived-en.json'):
        d = json.load(open(os.path.join(SRC, f), encoding='utf-8'))
        table = d.get('annotations', d.get('annotationsDerived', {}))
        known += [bare(e) for e in table.get('annotations', table)]
    have = set(known)
    rank, seen = [], set()
    def put(e):
        if e not in seen and is_emoji(e):
            seen.add(e); rank.append(e)
    for e in open(os.path.join(SRC, 'freq.txt'), encoding='utf-8').read().split('\n'):
        if e and not is_flag(bare(e)):
            put(neutral(bare(e), have))
    for e in ADD:
        put(bare(e))
    for flags in (False, True):
        for e in known:
            if is_flag(e) == flags and neutral(e, have) == e:
                put(e)
    return rank


def reader(code):
    """A word -> its Diafon letters in this language, or None where it cannot be read."""
    if code == 'en':
        read = lexicon.lex('en')['read']
        return read.get
    def spelled(w):
        try:
            return stages.convert(w, f'stage:{code}', 'script')
        except Exception:
            return None
    return spelled


def key(t):
    """The Diafon word as the keyboard looks it up (lower case, no tones), or None
    where something in it is no letter."""
    toks = script.read(t)
    if not toks or any(x.raw is not None for x in toks):
        return None
    return ud.normalize('NFC', script.write([script.Tok(x.comp, x.long, False) for x in toks])).lower()


# A language's words are found by a second form too, one point written as another:
# Hungarian ly is l̦ as spelled and j as said, and a person writes either.
ALSO = {'hu': ('ʎ', 'j')}


def also(k, a, b):
    a, b = script.point(a)[0], script.point(b)[0]
    return ud.normalize('NFC', script.write([script.Tok(b if x.comp == a else x.comp, x.long) for x in script.read(k)]))


def main():
    if not os.path.exists(os.path.join(SRC, 'freq.txt')):
        print(f'{OUT}: sources missing, kept as committed')
        return
    rank = order()
    at = {e: i for i, e in enumerate(rank)}
    # the emoji systems show with their variation selector keep it
    shown = {bare(e): e for e in open(os.path.join(SRC, 'freq.txt'), encoding='utf-8').read().split('\n') if e}
    extra = yaml.safe_load(open(EXTRA, encoding='utf-8')) or {}
    words = {}              # Diafon word -> {index into rank: bits}
    spell = {}              # English spelling -> Diafon word, for the words of the table
    for bit, code in enumerate(LANGS):
        if not os.path.exists(os.path.join(SRC, f'annotations-{code}.json')):
            print(f'  {code}: no CLDR annotations, skipped')
            continue
        named, read, cache = names(code), reader(code), {}
        def form(w):
            if w not in cache:
                t = read(w)
                cache[w] = key(t) if t else None
            return cache[w]
        crowd = {}
        for e in rank:
            for w in named.get(e, ([], [], []))[1]:
                crowd[w] = crowd.get(w, 0) + 1
        mine = {}           # this language's pairs: word -> {index: how (3 hand, 2 name, 1 keyword, 0 part)}
        for w, picks in (extra.get(code) or {}).items():
            k = form(ud.normalize('NFC', str(w).lower()))
            if not k:
                sys.exit(f'{EXTRA}: {code} {w}: cannot be read')
            for e in picks:
                if bare(e) not in at:
                    sys.exit(f'{EXTRA}: {code} {w}: {e} is not in the set')
                mine.setdefault(k, {})[at[bare(e)]] = 3
        for e in rank:
            whole, parts, own = named.get(e, ([], [], []))
            for w in whole + [p for p in parts if crowd[p] <= CROWD and p not in whole]:
                k = form(w)
                if k:
                    how = 2 if w in own else 1 if w in whole else 0
                    lst = mine.setdefault(k, {})
                    lst[at[e]] = max(lst.get(at[e], 0), how)
        for k in [k for k in mine if code in ALSO]:     # hel̦ is found by hej too: who writes j for ly
            j = also(k, *ALSO[code])
            if j != k:
                lst = mine.setdefault(j, {})
                for i, how in mine[k].items():
                    lst[i] = max(lst.get(i, 0), how)
        n = 0
        for k, lst in mine.items():
            # hand picks first, then the better named, then the most used
            for i in sorted(lst, key=lambda i: (-lst[i], i))[:PER_KEY]:
                into = words.setdefault(k, {})
                bits, how = into.get(i, (0, 0))
                into[i] = (bits | 1 << bit | (HAND if lst[i] == 3 else 0), max(how, lst[i]))
                n += 1
        if code == 'en':
            # English is read from the dictionary, which the keyboard does not carry: the
            # table's own English words go with it as spelled (what: wat)
            spell = {w: k for w, k in sorted(cache.items()) if k in mine and w != k and w not in SMALL}
        print(f'  {code}: {n} word-emoji pairs')
    def look(e):            # a lone symbol drawn as text by default gets the emoji selector
        if e in shown:
            return shown[e]
        return e + '\ufe0f' if len(e) == 1 and 0x2600 <= ord(e) <= 0x27BF else e
    def fold(w):
        return ''.join(c for c in ud.normalize('NFD', str(w).lower()) if not ud.combining(c))
    never = {code: sorted({fold(w) for w in ws}) for code, ws in (yaml.safe_load(open(NOT, encoding='utf-8')) or {}).items()}
    for code, ws in never.items():      # a word cannot be both picked for and offered nothing
        both = sorted(set(ws) & {fold(w) for w in (extra.get(code) or {})})
        if both:
            sys.exit(f'{NOT}: {code} {", ".join(both)}: also in {EXTRA}')
    # an English word's own hand picks, apart from those of a word that sounds the same (high, hi)
    picked = {ud.normalize('NFC', str(w).lower()): [at[bare(e)] for e in picks] for w, picks in sorted((extra.get('en') or {}).items())}
    out = {'rank': [look(e) for e in rank], 'langs': LANGS, 'spell': spell, 'not': never, 'picked': picked,
           'words': {k: [i * 1024 + v[i][1] * 256 + v[i][0] for i in sorted(v)] for k, v in sorted(words.items())}}
    json.dump(out, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print(f'{OUT}: {len(rank)} emoji, {len(words)} words, {len(spell)} English spellings · {os.path.getsize(OUT) // 1024} KB')


if __name__ == '__main__':
    main()
