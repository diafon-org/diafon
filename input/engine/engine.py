"""The typing engine: typed text -> points, by a compiled profile.

Engine(compiled) gives, for the profile kind `base-operators` (universal-v1):

  segments(text)    the typed text cut into segments: a base, the operators
                    after it, the length key, tone digits
  points(text)      -> the alphabet's tokens
  typed(tokens)     tokens -> the keys that type them
  render(text)      typed text -> script text
  stream(buffer)    the streaming commit rule -> (committed, pending)
  inventory()       every key sequence the profile types, short and long

strict=True raises ParseError on ill-formed input; strict=False passes it
through as typed, since a person may be typing a language the system does
not describe.
"""
from . import alphabet
from .alphabet import Tok


class ParseError(ValueError):
    pass


class Engine:
    def __init__(self, compiled):
        self.profile = compiled
        seg = compiled['segment']
        assert seg['kind'] == 'base-operators', seg['kind']
        self.bases = set(seg['bases'])
        self.length = seg['length']
        self.ops = set(seg['operators']) | {self.length}
        self.max_ops = seg['max_operators']
        self.keys = {k: ((v['to'][0], tuple(v['to'][1:])), v['long']) for k, v in compiled['keys'].items()}
        self._form = None

    def segments(self, text, strict=True):
        """-> list of segments, each a dict: kind 'form' | 'raw' | 'err', src
        (the typed characters), and for forms: form (base case kept) and tones."""
        out, i, n = [], 0, len(text)
        L = self.length
        while i < n:
            raw, ch = text[i], text[i].lower()
            if ch not in self.bases:
                if ch in self.ops or ch.isdigit():
                    if strict:
                        raise ParseError(f'position {i}: {text[i]!r} cannot start a segment')
                    out.append({'kind': 'err', 'src': text[i]})
                else:
                    out.append({'kind': 'raw', 'src': text[i]})
                i += 1
                continue
            j = i + 1
            ops = ''
            while j < n and text[j].lower() in self.ops:
                ops += text[j].lower()
                j += 1
            long = L in ops
            core = ops.replace(L, '')
            bad = None
            if len(core) > self.max_ops:
                bad = f'{text[i:j]}: more than {self.max_ops} operators'
            elif ops.count(L) > 1 or (long and not ops.endswith(L)):
                bad = f'{text[i:j]}: {L} must come last, once'
            tones = ''
            while j < n and text[j].isdigit():
                tones += text[j]
                j += 1
            if bad:
                if strict:
                    raise ParseError(bad)
                out.append({'kind': 'err', 'src': text[i:j]})
            else:
                out.append({'kind': 'form', 'src': text[i:j],
                            'form': raw + core + (L if long else ''), 'tones': tones})
            i = j
        return out

    def tokenize(self, text):
        return [('raw', s['src']) if s['kind'] == 'raw' else ('form', s['form'], s['tones'])
                for s in self.segments(text)]

    def comp(self, form):
        """A form -> (composition, long, caps); ParseError for one the profile does not type."""
        caps = form[0].isupper()
        form = form[0].lower() + form[1:]
        long = form.endswith(self.length) and len(form) > 1
        core = form[:-1] if long else form
        hit = self.keys.get(core)
        if hit is None:
            raise ParseError(f'{form}: no such form')
        if long and not hit[1]:
            raise ParseError(f'{form}: no long form')
        return hit[0], long, caps

    def points(self, text, strict=True):
        out = []
        for seg in self.segments(text, strict):
            if seg['kind'] != 'form':
                out += [Tok(raw=ch) for ch in seg['src']]
                continue
            try:
                c, long, caps = self.comp(seg['form'])
            except ParseError:
                if strict:
                    raise
                out += [Tok(raw=ch) for ch in seg['src']]
                continue
            out.append(Tok(c, long, caps, seg['tones'], src=seg['src']))
        return out

    def form(self, tok):
        """The keys that type a token (base case kept, tones after), or its raw character."""
        if tok.raw is not None:
            return tok.raw
        if self._form is None:
            self._form = {comp: key for key, (comp, _) in self.keys.items()}
        f = self._form[tok.comp] + (self.length if tok.long else '')
        return (f[0].upper() + f[1:] if tok.caps else f) + tok.tones

    def typed(self, tokens):
        return ''.join(self.form(t) for t in tokens)

    def glyph(self, form, join=False):
        c, long, caps = self.comp(form)
        return alphabet.glyph(c, long, caps, join)

    def render(self, text, strict=True, join=False):
        return alphabet.write(self.points(text, strict), join)

    def inventory(self):
        """Every form the profile types, lowercase, short then long, in key order."""
        out = []
        for key, (_, may_long) in sorted(self.keys.items()):
            out.append(key)
            if may_long:
                out.append(key + self.length)
        return out

    def stream(self, buffer):
        """The streaming commit rule: -> (committed, pending). Everything
        before the last segment is final, and so is a last segment that is
        not a form; a last form may still grow, so it stays pending."""
        segs = self.segments(buffer, strict=False)
        if not segs:
            return '', ''
        if segs[-1]['kind'] == 'form':
            head, tail = segs[:-1], segs[-1]['src']
        else:
            head, tail = segs, ''
        return self.render(''.join(s['src'] for s in head), strict=False), tail


class KeyEngine:
    """The engine for the profile kind `key-table`: the text is cut by longest
    match over the key table: a letter key and the operators after it. A
    doubled operator, after any letter, is the plain operator letter; an
    operator the letter does not take, or one with nothing to apply to,
    stands as its own letter. A digit after a point is its tone, a doubled
    digit the plain digit, two digits a number as typed (M61). A segment
    commits when the next one starts.

    A doubled consonant key is the long point, and an operator after it
    applies to both (nny). In diafon-v2 a mark named in `last` takes the
    last letter only (rrw: r and r̈), and with `third` three of the same
    consonant and a mark are two letters, the mark on the last (tttq: t and
    ṭ); a vowel is long by its own key (aq). The earlier profiles: in
    diafon-v1 a 0 after a point's keys leaves them as typed; a profile with
    `doubling: all` doubles vowels too (the anchor on a doubled vowel takes
    the second only), and one with a separator key closes a point with it
    (sato;oja, ni;3, s;y)."""

    def __init__(self, compiled):
        self.profile = compiled
        seg = compiled['segment']
        assert seg['kind'] == 'key-table', seg['kind']
        self.ops = set(seg['operators'])
        self.bases = set(seg['bases'])
        self.doubling = set(seg['doubling'])
        self.tones = compiled.get('tones', False)
        self.sep = seg.get('separator')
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
            if self.sep and ch == self.sep and out and out[-1][2] is True:      # the separator, right after a point
                nxt = low[i + 1] if i + 1 < n else None
                if nxt is None:                            # nothing typed after it yet: it may still be either
                    out.append((text[i], [Tok(raw=text[i])], 'separator'))
                    i += 1
                    continue
                if nxt in self.bases or nxt in self.ops or nxt.isdigit():
                    out.append((text[i], [], False))       # it closed the point; what follows starts anew
                    i += 1
                    if nxt not in self.bases:              # an operator or a digit with nothing to apply to
                        out.append((text[i], [Tok(raw=text[i])], False))
                        i += 1
                    continue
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
        if len(segs) > 1 and segs[-1][2] == 'separator':       # a point and the separator: both wait for the next key
            head, tail = segs[:-2], segs[-2][0] + segs[-1][0]
        elif segs and (segs[-1][2] or self.partial(segs) is not None):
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
    return KeyEngine(compiled) if compiled['segment']['kind'] == 'key-table' else Engine(compiled)
