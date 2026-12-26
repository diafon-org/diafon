// The Diafon typing in the browser and in Node: one compiled profile
// (spec/diafon-v2.json) in, script text out. No other table is needed: each
// key of the profile carries the letters it writes.
//
//   const keys = DiafonKeys.create(profile)
//   keys.render(typed, {join})   typed text -> script text
//   keys.stream(buffer)          -> [committed script text, pending keys]: what a
//                                keyboard commits, and the last letter still open
//   keys.segments(typed)         -> [{typed, script, letter, plain}]: key by key, for a lesson
//
// The rules are the profile's (see its yaml): the text is cut by longest match
// over the key table; a doubled letter key is the long letter (both keys in
// capitals: both letters capitals), and an operator after it applies to both
// (the anchor on a doubled vowel takes the second only: aay is a and a̦); a
// doubled operator, or one with nothing to apply to, is the plain letter; a
// digit after a letter is its tone, a doubled digit the plain digit, and two
// digits a number as typed (M61). The separator key after a letter closes it
// and writes nothing when a letter, an operator or a digit follows (sato;oja,
// ni;3, s;y); before anything else it is the key's own character. Version 1's
// profile has no separator: there a 0 after a letter leaves it as its keys.
(function (root) {
  'use strict';
  const isDigit = ch => /^\p{Nd}$/u.test(ch);
  const isUpper = ch => ch !== ch.toLowerCase() && ch === ch.toUpperCase();

  function create(profile) {
    const seg = profile.segment;
    const ops = new Set(seg.operators), bases = new Set(seg.bases), doubling = new Set(seg.doubling);
    const keys = profile.keys, tones = !!profile.tones, signs = profile.tone_signs || {};
    const sep = seg.separator || null, zero = seg.zero !== false;
    const glide = (ch, key) => 'aeiou'.includes(ch) && keys[key].to.slice(1).includes('anchor');

    function cut(text) {
      const chars = Array.from(text), low = chars.map(c => c.toLowerCase()), n = chars.length, out = [];
      let i = 0;
      while (i < n) {
        const ch = low[i], prev = out[out.length - 1];
        if (sep && ch === sep && prev && prev.raw === undefined) {      // the separator, right after a letter
          const nxt = i + 1 < n ? low[i + 1] : null;
          if (nxt === null) { out.push({ typed: chars[i], raw: chars[i], sep: true }); i++; continue; }   // it may still be either
          if (bases.has(nxt) || ops.has(nxt) || isDigit(nxt)) {
            out.push({ typed: chars[i], raw: '' });            // it closed the letter; what follows starts anew
            i++;
            if (!bases.has(nxt)) { out.push({ typed: chars[i], raw: chars[i] }); i++; }   // an operator or a digit with nothing to apply to
            continue;
          }
        }
        if (!bases.has(ch)) { out.push({ typed: chars[i], raw: chars[i] }); i++; continue; }
        let j = i + 1;
        let double = doubling.has(ch) && j < n && low[j] === ch;
        if (double) j++;
        let key = ch, escaped = null;
        while (j < n && ops.has(low[j])) {
          if (j + 1 < n && low[j + 1] === low[j]) { escaped = chars[j]; break; }
          if (!(key + low[j] in keys)) break;
          key += low[j]; j++;
        }
        // a 0 after the letter's keys: the keys stand as typed (a doubled 0 is the plain digit)
        if (tones && zero && escaped === null && j < n && chars[j] === '0' && !(j + 1 < n && chars[j + 1] === '0')) {
          out.push({ typed: chars.slice(i, j + 1).join(''), raw: chars.slice(i, j).join(''), plain: true });
          i = j + 1; continue;
        }
        let tone = '';
        // one digit is the tone; doubled it is the plain digit; before another digit it starts a number (M61)
        if (tones && escaped === null && j < n && isDigit(chars[j])) {
          if (j + 1 < n && chars[j + 1] === chars[j]) escaped = chars[j];
          else if (!(j + 1 < n && isDigit(chars[j + 1]))) { tone = chars[j]; j++; }
        }
        if (double && glide(ch, key)) {
          // a glide after its own vowel (saa̦ala): the anchor takes the second letter only
          out.push({ typed: chars[i], key: ch, long: false, caps: isUpper(chars[i]), all: false, tones: '' });
          i++; double = false;
        }
        out.push({ typed: chars.slice(i, j).join(''), key, long: keys[key].long || double, caps: isUpper(chars[i]), all: double && isUpper(chars[i]) && isUpper(chars[i + 1]), tones: tone });
        if (escaped !== null) { out.push({ typed: chars.slice(j, j + 2).join(''), raw: escaped }); j += 2; }
        i = j;
      }
      return out;
    }

    function glyph(s, join) {
      if (s.raw !== undefined) return s.raw;
      const w = keys[s.key].writes;
      let g;
      if (s.all && w.joined) g = w.capital + (join ? '\u200d' : '') + w.capital;
      else if (s.long && join && w.joined) g = s.caps ? w.joined_capital : w.joined;
      else if (s.long) g = s.caps ? w.long_capital : w.long;
      else g = s.caps ? w.capital : w.glyph;
      return g + Array.from(s.tones).map(d => (d in signs ? signs[d] : d)).join('');
    }

    const render = (text, opts) => cut(text).map(s => glyph(s, opts && opts.join)).join('');
    function stream(buffer) {
      const segs = cut(buffer);
      const last = segs[segs.length - 1];
      if (segs.length > 1 && last.sep)          // a letter and the separator: both wait for the next key
        return [segs.slice(0, -2).map(s => glyph(s, false)).join(''), segs[segs.length - 2].typed + last.typed];
      const open = segs.length && (last.raw === undefined || last.plain);      // x0 may still be x00
      const head = open ? segs.slice(0, -1) : segs;
      return [head.map(s => glyph(s, false)).join(''), open ? segs[segs.length - 1].typed : ''];
    }
    const segments = text => cut(text).map(s => ({ typed: s.typed, script: glyph(s, false), letter: s.raw === undefined || !!s.plain, plain: !!s.plain }));
    return { render, stream, segments, profile };
  }

  const api = { create };
  if (typeof module !== 'undefined' && module.exports) module.exports = api; else root.DiafonKeys = api;
})(typeof self !== 'undefined' ? self : this);
