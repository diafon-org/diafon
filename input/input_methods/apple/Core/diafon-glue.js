// What the Apple input methods ask of the alphabet (diafon-core.js) and the
// typing (diafon-keys.js), as plain functions on plain values, so the Swift
// side (Diafon.swift) passes strings in and takes strings out.
//
// What is typed is written in Diafon ('script'), or left as its keys
// ('transport', the escape path). A source of a conversion is 'script' or
// 'stage:<code>' (a language's spelling); its target is Diafon.
(function (root) {
  'use strict';
  var core = null, keys = null, signs = [], spec = null;

  root.diafonInit = function (specJson, profileJson, tablesJson) {
    spec = JSON.parse(specJson);
    var tables = tablesJson ? JSON.parse(tablesJson) : {};
    var profile = JSON.parse(profileJson);
    core = root.DiafonCore.create(spec);
    profileOf = profile;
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

  /* An operator key after a letter that does not take it: its own letter (tw), or with
     `drop` nothing, and only the doubled one writes the letter (tww). */
  var profileOf = null;
  root.diafonUnused = function (drop) {
    keys = root.DiafonKeys.create(profileOf, drop ? { unused: 'drop' } : null);
    byGlyph = null;
  };

  function toneless(s) { return signs.reduce(function (t, g) { return t.split(g).join(''); }, s); }

  /* What was typed, written out: in Diafon, or ('transport') as its keys. */
  root.diafonRender = function (typed, target, tones, join) {
    if (target === 'transport') return typed;
    var script = keys.render(typed, { join: join });
    return tones ? script : toneless(script);
  };

  /* The streaming rule: [what is final, written out; the keys still open].
     A letter stays open while the next key could still change it, and with it the
     letters before it that it may still change (tttq is t and ṭ). */
  root.diafonStream = function (buffer, target, tones, join) {
    var st = keys.stream(buffer, { join: join }), tail = st[1];
    if (target === 'transport') return [buffer.slice(0, buffer.length - tail.length), tail];
    return [tones ? st[0] : toneless(st[0]), tail];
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
     operator key after a letter that takes it is doubled, and so is a digit after a letter. */
  var byGlyph = null, byLong = null, ops = null, starts = null;
  root.diafonKeys = function (script) {
    var seg = keys.profile.segment;
    if (!byGlyph) {
      byGlyph = {}; byLong = {}; ops = seg.operators; starts = {};
      Object.keys(keys.profile.keys).forEach(function (k) {
        var v = keys.profile.keys[k], m = v.long ? byLong : byGlyph, g = v.long ? v.writes.long : v.writes.glyph;
        for (var n = 1; n <= k.length; n++) starts[k.slice(0, n)] = true;
        if (v.alias) return;
        if (!(g in m) || k.length < m[g].length) m[g] = k;
      });
    }
    var out = '', letter = false, sep = seg.separator || '', single = '', plain = '', lastKey = '';
    var lastOnly = seg.last || [];
    // a digit in a Diafon text is a plain digit (a tone is its sign): the first one after a letter is doubled
    script.split(/([0-9]+)/).forEach(function (part, n) {
      // (a number of two digits or more is typed as it is, unless it starts with a doubled one)
      if (n % 2) { out += (letter && (part.length < 2 || part[1] === part[0]) ? part[0] : '') + part; letter = false; single = ''; plain = ''; return; }
      core.read(part).forEach(function (t) {
        if (t.raw !== undefined && t.raw !== null) {
          // (in a profile with the third letter, only where the letter takes the key: tw stands as typed)
          var takes = !seg.third || starts[lastKey + t.raw.toLowerCase()];
          out += letter && takes && ops.indexOf(t.raw.toLowerCase()) >= 0 ? t.raw + t.raw : t.raw;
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
        lastKey = base;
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
