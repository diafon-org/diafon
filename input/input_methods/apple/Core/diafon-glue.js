// What the Apple input methods ask of the alphabet (diafon-core.js) and the
// typing (diafon-keys.js), as plain functions on plain values, so the Swift
// side (Diafon.swift) passes strings in and takes strings out.
//
// An output is 'script' (Diafon), 'stage:<code>' (a language's spelling) or
// 'transport' (the keys as typed, the escape path).
(function (root) {
  'use strict';
  var core = null, keys = null, signs = [], spec = null;

  root.diafonInit = function (specJson, profileJson, tablesJson) {
    spec = JSON.parse(specJson);
    var tables = tablesJson ? JSON.parse(tablesJson) : {};
    var profile = JSON.parse(profileJson);
    core = root.DiafonCore.create(spec);
    keys = root.DiafonKeys.create(profile);
    // a spelling the apps carry as a table (Mandarin's pinyin syllables) is written like a lettered one
    Object.keys(tables).forEach(function (code) { core.addLexicon(code, tables[code]); });
    signs = Object.keys(profile.tone_signs || {}).map(function (d) { return profile.tone_signs[d]; }).filter(Boolean);
    return JSON.stringify({
      version: spec.version, typing: profile.id, operators: profile.segment.operators,
      stages: Object.keys(spec.stages).map(function (code) {
        var st = spec.stages[code], lexical = st.state === 'lexical' && !tables[code];
        return { code: code, name: st.name, lexical: lexical, sample: st.sample || '' };
      }),
    });
  };

  // a key of a word: a letter, a digit, and in an earlier profile a letter key that is a sign and the separator
  function wordKey(ch) {
    var seg = keys.profile.segment;
    return /^[A-Za-z0-9]$/.test(ch) || seg.bases.indexOf(ch) >= 0 || ch === seg.separator;
  }

  function toneless(s) { return signs.reduce(function (t, g) { return t.split(g).join(''); }, s); }

  // script text written out: as it is, or in a language's spelling
  function out(script, target, tones) {
    if (!tones) script = toneless(script);
    return target === 'script' ? script : core.convert(script, 'script', target);
  }

  /* What was typed, written out. A letter left as its keys (a 0 after it: x0) is no
     letter of the alphabet's, so a language's spelling does not respell it: tax0i is taxi. */
  root.diafonRender = function (typed, target, tones, join) {
    if (target === 'transport') return typed;
    if (target !== 'script' && typed.indexOf('0') >= 0) {
      var parts = [''], plain = false;
      keys.segments(typed).forEach(function (s) {
        if (s.plain) { parts.push(s.script, ''); plain = true; } else parts[parts.length - 1] += s.typed;
      });
      if (plain) return parts.map(function (part, n) { return n % 2 || !part ? part : root.diafonRender(part, target, tones, join); }).join('');
    }
    return out(keys.render(typed, { join: join && target === 'script' }), target, tones);
  };

  /* The streaming rule: [what is final, written out; the keys still open].
     A letter stays open while the next key could still change it. Wordwise, for
     a language's spelling, the whole word being typed stays open: a spelling can
     depend on the letter that follows. */
  root.diafonStream = function (buffer, target, tones, join, wordwise) {
    var head, tail;
    if (wordwise) {
      var chars = Array.from(buffer), i = chars.length;
      while (i > 0 && wordKey(chars[i - 1])) i--;
      head = chars.slice(0, i).join(''); tail = chars.slice(i).join('');
    } else {
      var st = keys.stream(buffer);               // the open letter, or the run of letters a later key may still change
      tail = st[1];
      head = buffer.slice(0, buffer.length - tail.length);
      // a separator that closed the last final letter wrote nothing: the head is what the stream made final
      // (and with the third letter the letters before it are the stream's too: tttq is t and ṭ)
      if ((keys.profile.segment.separator || keys.profile.segment.third) && target !== 'transport') return [st[0] ? out(st[0], target, tones) : '', tail];
    }
    return [head ? root.diafonRender(head, target, tones, join) : '', tail];
  };

  /* A text read in one source and written in a target ('transport' as a
     source: the keys as typed). */
  root.diafonConvert = function (text, source, target, tones, join) {
    if (source === 'transport') { text = keys.render(text); source = 'script'; }
    if (target === 'transport') target = 'script';
    var r = core.convert(text, source, target, { join: join && target === 'script' });
    return tones ? r : toneless(r);
  };

  /* The keys that type a Diafon text: what to press for it. A long consonant is its key
     with the letter doubled (nny); a long glide, and a long consonant with a mark that takes
     the last letter only, is its key twice (uyuy, rwrw); a long vowel has its own key. After
     the same consonant plain, a third letter parts the two (tttq: t and ṭ). A plain
     operator key or digit after a letter is doubled. */
  var byGlyph = null, byLong = null, ops = null;
  root.diafonKeys = function (script) {
    var seg = keys.profile.segment;
    if (!byGlyph) {
      byGlyph = {}; byLong = {}; ops = seg.operators;
      Object.keys(keys.profile.keys).forEach(function (k) {
        var v = keys.profile.keys[k], m = v.long ? byLong : byGlyph, g = v.long ? v.writes.long : v.writes.glyph;
        if (v.alias) return;
        if (!(g in m) || k.length < m[g].length) m[g] = k;
      });
    }
    var out = '', letter = false, sep = seg.separator || '', single = '', plain = '';
    var lastOnly = seg.last || [];
    // a digit in a Diafon text is a plain digit (a tone is its sign): the first one after a letter is doubled
    script.split(/([0-9]+)/).forEach(function (part, n) {
      // (a number of two digits or more is typed as it is, unless it starts with a doubled one)
      if (n % 2) { out += (letter && (part.length < 2 || part[1] === part[0]) ? part[0] : '') + part; letter = false; single = ''; plain = ''; return; }
      core.read(part).forEach(function (t) {
        if (t.raw !== undefined && t.raw !== null) {
          out += letter && ops.indexOf(t.raw.toLowerCase()) >= 0 ? t.raw + t.raw : t.raw;
          letter = false; single = ''; plain = '';
          return;
        }
        var one = function (long) { return core.write([{ c: t.c, long: long, caps: false, tones: '' }]); };
        var k = t.long && byLong[one(true)];
        var doubled = false;
        var marks = function (k) { return keys.profile.keys[k].to.slice(1); };
        var isGlide = function (k) { return 'aeiou'.indexOf(k[0]) >= 0 && marks(k).indexOf('anchor') >= 0; };
        var isLast = function (k) { return marks(k).some(function (m) { return lastOnly.indexOf(m) >= 0; }); };
        // a long letter: its first key doubled; a long glide is the glide twice (uyuy), and so is a
        // long consonant whose mark takes the last letter only (rwrw)
        var base = k;                                   // the key of the letter once
        if (!k) { k = base = byGlyph[one(false)]; if (k && t.long) { if (isGlide(k) || isLast(k)) k = k + k; else { k = k[0] + k; doubled = true; } } }
        if (!k) { out += core.write([t]); letter = false; single = ''; plain = ''; return; }
        // after a letter typed with its one key, the same key again would make it long: the separator
        // keeps them apart (o;o), but for a glide after its own vowel (aay is a and a̦)
        if (sep && single === k[0] && !(!doubled && isGlide(base))) out += sep;
        // the same consonant plain before a marked one: a third letter parts them (tttq), and the
        // long marked one is then its key twice (tttqtq)
        if (seg.third && plain === k[0] && base.length > 1 && !isLast(base)) {
          out += plain;
          if (doubled) { k = base + base; doubled = false; }
        }
        // a long capital written with both letters capitals (KK) is typed with both keys capitals
        var both = doubled && t.caps && t.src && t.src === t.src.toUpperCase();
        out += (t.caps ? k.slice(0, both ? 2 : 1).toUpperCase() + k.slice(both ? 2 : 1) : k) + (t.tones || '');
        letter = !t.tones;                              // after a tone digit, a y, q or digit is plain already
        single = !t.tones && k.length === 1 ? k : '';
        plain = !t.tones && seg.doubling.indexOf(k[0]) >= 0 && base.length === 1 ? k[0] : '';
      });
    });
    return out;
  };

  /* The sources a text may be in, best first: [[source, share of its letters read], ...]. */
  root.diafonDetect = function (text, prefer) { return core.detect(text, { prefer: prefer }); };
  root.diafonSourceFor = function (text, target, prefer) { return core.sourceFor(text, target, { prefer: prefer }); };
})(typeof globalThis !== 'undefined' ? globalThis : this);
