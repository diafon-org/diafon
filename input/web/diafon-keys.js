// The Diafon typing in the browser and in Node: one compiled profile
// (spec/diafon-v2.json) in, script text out. No other table is needed: each
// key of the profile carries the letters it writes.
//
//   const keys = DiafonKeys.create(profile, {unused})   unused: 'drop' (see below)
//   keys.render(typed, {join})   typed text -> script text
//   keys.stream(buffer, {join})  -> [committed script text, pending keys]: what a
//                                keyboard commits, and the last letter still open
//   keys.segments(typed)         -> [{typed, script, letter, plain}]: key by key, for a lesson
//
// The rules are the profile's (see its yaml): the text is cut by longest match
// over the key table, a letter key and the operators after it. A doubled
// consonant key is the long letter (both keys in capitals: both letters
// capitals), and an operator after it applies to both (nny); a mark the
// profile names in `last` takes the last letter only (rrw: r and r̈), and
// with `third` three of the same consonant and a mark are two letters, the
// mark on the last (tttq: t and ṭ). A doubled operator is the plain letter
// after any letter; an operator the letter does not take, or one with
// nothing to apply to, stands as its own letter. A digit after a letter is
// its tone, a doubled digit the plain digit, and two digits a number as
// typed (M61). Version 1's profile: a 0 after a letter leaves it as its keys.
//
// With {unused: 'drop'} an operator after a letter that does not take it writes
// nothing (tw is t), and only the doubled one writes its letter (tww is tw); an
// operator with no letter before it stays its own letter (we, you).
(function (root) {
  'use strict';
  const isDigit = ch => /^\p{Nd}$/u.test(ch);
  const isUpper = ch => ch !== ch.toLowerCase() && ch === ch.toUpperCase();

  function create(profile, options) {
    const drop = !!options && options.unused === 'drop';
    const seg = profile.segment;
    const ops = new Set(seg.operators), bases = new Set(seg.bases), doubling = new Set(seg.doubling);
    const keys = profile.keys, tones = !!profile.tones, signs = profile.tone_signs || {};
    const sep = seg.separator || null, zero = seg.zero !== false;
    const lastOnly = new Set(seg.last || []), third = !!seg.third;
    const prefixes = new Set();
    for (const k of Object.keys(keys)) for (let m = 1; m <= k.length; m++) prefixes.add(k.slice(0, m));
    const marks = key => keys[key].to.slice(1);
    // the mark takes the second letter only: a glide after its own vowel (saa̦ala), the syllable's vowel after its own consonant (berr̈)
    const second = (ch, key) => ('aeiou'.includes(ch) && marks(key).includes('anchor')) || marks(key).some(m => lastOnly.has(m));

    // the longest key from the letter at i with the operators from j on -> [key, end, escaped]:
    // a doubled operator right after the key is the escape; inside a key not yet whole it ends the match
    function match(low, i, j) {
      const n = low.length;
      let key = low[i], end = j, cand = low[i], k = j;
      while (k < n && ops.has(low[k])) {
        // (doubled after a letter that does not take it, it is no escape: the letters stand as typed)
        if (k + 1 < n && low[k + 1] === low[k]) return [key, end, k === end && prefixes.has(cand + low[k])];
        cand += low[k];
        if (!prefixes.has(cand)) break;
        k++;
        if (cand in keys) { key = cand; end = k; }
      }
      return [key, end, false];
    }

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
        if (!bases.has(ch)) {
          // an operator the letter before it does not take: its own letter, or (unused: 'drop') nothing
          const after = drop && ops.has(ch) && prev && (prev.raw === undefined || prev.dropped);
          if (after && i + 1 < n && low[i + 1] === ch) { out.push({ typed: chars[i] + chars[i + 1], raw: chars[i] }); i += 2; continue; }   // doubled: the letter
          out.push(after ? { typed: chars[i], raw: '', dropped: true } : { typed: chars[i], raw: chars[i] });
          i++; continue;
        }
        let j = i + 1;
        let double = doubling.has(ch) && j < n && low[j] === ch;
        if (double) j++;
        if (double && third && j < n && low[j] === ch) {
          // three of the same consonant: a mark below after them takes the last only (tttq: t and ṭ);
          // a longer run gives up its first letter (ttttq: t, t and ṭ)
          let run = j + 1;
          while (run < n && low[run] === ch) run++;
          const marked = match(low, run - 1, run)[0];
          if (marked !== ch && !marks(marked).some(m => lastOnly.has(m))) {
            const take = run - i > 3 ? 1 : 2;                // the letter, and with it the one that parts
            out.push({ typed: chars.slice(i, i + take).join(''), key: ch, long: false, caps: isUpper(chars[i]), all: false, tones: '' });
            i += take; continue;
          }
        }
        const m = match(low, i, j);
        const key = m[0];
        j = m[1];
        let escaped = m[2] ? chars[j] : null;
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
        if (double && second(ch, key)) {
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
    function stream(buffer, opts) {
      const join = !!(opts && opts.join), glyph0 = glyph;
      const segs = cut(buffer);
      const last = segs[segs.length - 1];
      if (segs.length > 1 && last.sep)          // a letter and the separator: both wait for the next key
        return [segs.slice(0, -2).map(s => glyph0(s, join)).join(''), segs[segs.length - 2].typed + last.typed];
      const isOp = s => s.raw !== undefined && !s.plain && ops.has(s.typed.toLowerCase());
      const letter = s => s.raw === undefined;
      let k = segs.length - 1;
      while (k > 0 && isOp(segs[k])) k--;        // a key not yet whole (lq, on the way to lqw) waits for the next key
      let partial = false;
      if (k < segs.length - 1 && letter(segs[k])) {
        let typed = segs.slice(k).map(s => s.typed).join('').toLowerCase();
        if (typed[0] === typed[1]) typed = typed.slice(1);
        partial = prefixes.has(typed) && !(typed in keys);
      }
      if (!partial) {
        const open = segs.length && (last.raw === undefined || last.plain);      // x0 may still be x00
        if (!open) return [segs.map(s => glyph0(s, join)).join(''), ''];
        k = segs.length - 1;
      }
      if (third && letter(segs[k])) {            // a run of one consonant waits whole: a mark may still part it (tttq)
        const ch = segs[k].typed[0].toLowerCase(), only = s => letter(s) && Array.from(s.typed.toLowerCase()).every(c => c === ch);
        if (only(segs[k])) while (k > 0 && only(segs[k - 1])) k--;
      }
      return [segs.slice(0, k).map(s => glyph0(s, join)).join(''), segs.slice(k).map(s => s.typed).join('')];
    }
    const segments = text => cut(text).map(s => ({ typed: s.typed, script: glyph(s, false), letter: s.raw === undefined || !!s.plain, plain: !!s.plain }));
    return { render, stream, segments, profile };
  }

  const api = { create };
  if (typeof module !== 'undefined' && module.exports) module.exports = api; else root.DiafonKeys = api;
})(typeof self !== 'undefined' ? self : this);
