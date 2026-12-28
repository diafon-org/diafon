"""The typing engine: typed text -> points, by a compiled profile.

KeyEngine(compiled), or make(compiled), gives:

  segments(text)    the typed text cut into segments: a letter key, the
                    operators after it, tone digits
  points(text)      -> the alphabet's tokens
  render(text)      typed text -> script text
  stream(buffer)    the streaming commit rule -> (committed, pending)
  inventory()       every key sequence the profile types

What the profile does not type passes through as typed, since a person may
be typing a language the system does not describe.
"""
from . import alphabet
from .alphabet import Tok


class KeyEngine:
    """The text is cut by longest match over the key table: a letter key and
    the operators after it. A doubled operator after a letter that takes it
    is the plain operator letter (syy: sy); an operator the letter does not
    take, or one with nothing to apply to, stands as its own letter. A digit after a point is its tone, a doubled
    digit the plain digit, two digits a number as typed (M61). A segment
    commits when the next one starts.

    A doubled consonant key is the long point, and an operator after it
    applies to both (nny). In diafon-v2 a mark named in `last` takes the
    last letter only (rrw: r and r̈), and with `third` three of the same
    consonant and a mark are two letters, the mark on the last (tttq: t and
    ṭ); a vowel is long by its own key (aq). In diafon-v1 a 0 after a point's
    keys leaves them as typed."""

    def __init__(self, compiled):
        self.profile = compiled
        seg = compiled['segment']
        assert seg['kind'] == 'key-table', seg['kind']
        self.ops = set(seg['operators'])
        self.bases = set(seg['bases'])
        self.doubling = set(seg['doubling'])
        self.tones = compiled.get('tones', False)
        self.zero = seg.get('zero', True)
        self.last = set(seg.get('last', ()))
        self.third = seg.get('third', False)
        self.keys = {k: ((v['to'][0], tuple(v['to'][1:])), v['long']) for k, v in compiled['keys'].items()}
        self.prefixes = {k[:m] for k in self.keys for m in range(1, len(k) + 1)}

    def match(self, low, i, j):
        """The longest key from the letter at i with the operators from j on -> (key, end, escaped):
        a doubled operator right after the key is the escape; inside a key not yet whole it ends the match."""
        n = len(low)
        key, end, cand, k = low[i], j, low[i], j
        while k < n and low[k] in self.ops:
            if k + 1 < n and low[k + 1] == low[k]:         # a doubled operator: the plain letter, where the letter takes it
                return key, end, (k == end and cand + low[k] in self.prefixes)
            cand += low[k]
            if cand not in self.prefixes:
                break
            k += 1
            if cand in self.keys:
                key, end = cand, k
        return key, end, False

    def segments(self, text):
        """-> [(typed, tokens, is a point)]: a point with the keys that typed
        it (base, doubling, operators, tone digits), or what passes as it is."""
        out, i, n = [], 0, len(text)
        low = text.lower()
        while i < n:
            ch = low[i]
            if ch not in self.bases:                       # an operator with nothing to apply to, a digit, anything else
                out.append((text[i], [Tok(raw=text[i])], False))
                i += 1
                continue
            j = i + 1
            double = ch in self.doubling and j < n and low[j] == ch
            if double:
                j += 1
            if double and self.third and j < n and low[j] == ch:
                # three of the same consonant: a mark below after them takes the last only (tttq: t and ṭ);
                # a longer run gives up its first letter (ttttq: t, t and ṭ)
                run = j + 1
                while run < n and low[run] == ch:
                    run += 1
                key, _, _ = self.match(low, run - 1, run)
                if key != ch and not (set(self.keys[key][0][1]) & self.last):
                    plain = Tok(self.keys[ch][0], False, text[i].isupper(), src=text[i])
                    if run - i > 3:
                        out.append((text[i], [plain], True))
                        i += 1
                    else:
                        out.append((text[i:i + 2], [plain], True))     # the letter, and the one that parts
                        i += 2
                    continue
            key, j, escaped = self.match(low, i, j)
            escaped = text[j] if escaped else None
            # a 0 after the letter's keys: the keys stand as typed (a doubled 0 is the plain digit)
            if self.tones and self.zero and not escaped and j < n and text[j] == '0' and not (j + 1 < n and text[j + 1] == '0'):
                out.append((text[i:j + 1], [Tok(raw=c) for c in text[i:j]], True))
                i = j + 1
                continue
            tones = ''
            if self.tones and not escaped and j < n and text[j].isdigit():
                if j + 1 < n and text[j + 1] == text[j]:   # a doubled digit: the plain digit
                    escaped = text[j]
                elif not (j + 1 < n and text[j + 1].isdigit()):   # before another digit it starts a number (M61)
                    tones = text[j]
                    j += 1
            comp, long = self.keys[key]
            if double and ((ch in alphabet.VOWELS and 'anchor' in comp[1]) or set(comp[1]) & self.last):
                # the mark takes the second letter only: a glide after its own vowel (saa̦ala), the
                # syllable's vowel after its own consonant (berr̈); the long one is the letter twice
                out.append((text[i], [Tok(self.keys[ch][0], False, text[i].isupper(), src=text[i])], True))
                i += 1
                double = False
            caps = text[i].isupper() and (alphabet.ALL if double and text[i + 1].isupper() else True)   # KK: both capitals
            out.append((text[i:j], [Tok(comp, long or double, caps, tones, src=text[i:j])], True))
            if escaped:
                out.append((text[j:j + 2], [Tok(raw=escaped)], False))
                j += 2
            i = j
        return out

    def points(self, text, strict=False):
        return [t for _, toks, _ in self.segments(text) for t in toks]

    def render(self, text, strict=False, join=False):
        return alphabet.write(self.points(text), join)

    def inventory(self):
        return sorted(self.keys)

    def partial(self, segs):
        """Where a key not yet whole starts at the end of the segments (lq, on the way to lqw), or None:
        a letter and operators it does not take so far, which the next key may complete."""
        k = len(segs) - 1
        while k > 0 and segs[k][2] is False and segs[k][0].lower() in self.ops:
            k -= 1
        if k == len(segs) - 1 or segs[k][2] is not True:
            return None
        typed = ''.join(s[0] for s in segs[k:]).lower()
        if typed[0] == typed[1]:               # a doubled letter: its key is the letter once
            typed = typed[1:]
        return k if typed in self.prefixes and typed not in self.keys else None

    def stream(self, buffer):
        """-> (committed, pending): a last segment that is a point may still
        grow (a doubling, an operator, a tone), so it stays pending."""
        segs = self.segments(buffer)
        if segs and (segs[-1][2] or self.partial(segs) is not None):
            k = self.partial(segs)
            if k is None:
                k = len(segs) - 1
            if self.third:                     # a run of one consonant waits whole: a mark may still part it (tttq)
                ch = segs[k][0][0].lower()
                if not segs[k][0].lower().strip(ch):
                    while k > 0 and segs[k - 1][2] is True and not segs[k - 1][0].lower().strip(ch):
                        k -= 1
            head, tail = segs[:k], ''.join(s[0] for s in segs[k:])
        else:
            head, tail = segs, ''
        return alphabet.write([t for _, toks, _ in head for t in toks]), tail


def make(compiled):
    return KeyEngine(compiled)
