#!/usr/bin/env python3
"""The profiles, as tests. Run: python3 tests/test_profile.py  (or pytest tests/)

1. spec/<id>.json is what scripts/compile_profile.py writes now.
2. A profile is sound: every key is a letter and operators, every prefix of
   a key is a key, every target is a composition of the alphabet,
   no two keys type the same letter, and each key types exactly its letter.
3. The profile's own vectors hold, and a few sentences by hand.
4. diafon-v2 types every named point of the alphabet, a consonant long by
   doubling and a vowel by its own key, and so writes every language of
   the alphabet in full.

The profiles of the alphabet's version as it is now are tested. An older
one (diafon-v1, alphabet 1) is immutable and stays as it was compiled.
"""
import glob
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
sys.path.insert(0, os.path.join(ROOT, 'scripts'))
import compile_profile
from engine import alphabet, profile
from engine.engine import make

IDS = compile_profile.current()
NOW = 'diafon-v2'


def test_current():
    for pid in IDS:
        fresh = json.loads(json.dumps(compile_profile.build(pid), ensure_ascii=False))
        assert fresh == profile.compiled(pid), f'spec/{pid}.json is stale: run scripts/compile_profile.py'


def test_sound():
    for pid in IDS:
        c = profile.compiled(pid)
        eng = make(c)
        seen = {}
        for key, v in c['keys'].items():
            comp = (v['to'][0], tuple(v['to'][1:]))
            assert comp in alphabet.COMPS, (pid, key)
            assert v['point'] == alphabet.NAME.get(comp), (pid, key)
            for i in range(1, len(key)):                  # a prefix is a key, or it writes its own letters (lq, on the way to lqw)
                assert key[:i] in c['keys'] or eng.render(key[:i]) == key[:i], (pid, key, 'a prefix writes something else')
            if not v.get('alias'):
                assert seen.setdefault((comp, v['long']), key) == key, (pid, key, seen[comp, v['long']])
            toks = eng.points(key)
            assert len(toks) == 1 and toks[0].comp == comp and toks[0].long == v['long'], (pid, key)
            assert alphabet.read(eng.render(key))[0].comp == comp, (pid, key)          # the script reads back as that letter


def test_vectors():
    for pid in IDS:
        c = profile.compiled(pid)
        eng = make(c)
        v = c['vectors']
        for t, want in v['render']:
            assert eng.render(t) == want, (t, eng.render(t), want)
        for t, want in v['joined']:
            assert eng.render(t, join=True) == want, (t, want)
        for t, steps in v['stream'].items():
            assert compile_profile.trace(eng, t) == steps, t
    eng = make(profile.compiled(NOW))
    for typed, want in [('cqak a joq soq', 'c̣ak a jó só'), ('tqinqk dqis sqip uyi', 'ṭiṇk ḍis ṣip u̦i'), ('ssq', 'ṣṣ'), ('syy', 'sy'),
                        ('you quick we bq', 'you quick we bq'), ('my by', 'm̦ b̦'), ('cyunq1kuo2', 'c̦uṇˉkuoˊ'), ('ni3 kqau3', 'niˇ ḳauˇ'),
                        ('2x', '2x'), ('bomq vemq', 'boṃ veṃ'), ('kqwalb', 'k̤alb'), ('eqw owq oqw', 'ẹ́ ő ọ́'), ('aw ay', 'ä a̦'),
                        ('rw rqw ry', 'r̈ r̤ r̦'), ('nwne mwtu vlwk', 'n̈ne m̈tu vl̈k'), ('h22o', 'h2o'),
                        ('ahqmad sahhqal', 'aʼmad saʼʼal'), ("don't", "don't"), ('kasya kasqwa sqwajf', 'kașa kas̤a s̤ajf'), ('iy uwy', 'iy ü̦'),
                        ('satooja aa aaq', 'satooja aa aá'), ('szo; es a;b', 'szo; es a;b'), ('tw sweet two', 'tw sweet two'),
                        ('tww oww', 'tww ow'), ('rq lq lqw', 'rq lq l̤'), ('saayala huuya auyuyal', 'saa̦ala huu̦a au̦u̦al'),
                        ('Aq AQ SSQ Ssq', 'Á Á ṢṢ Ṣṣ'), ('nny ttqw', 'n̦n̦ t̤t̤'), ('berrw nnw rwrw', 'berr̈ nn̈ r̈r̈'),
                        ('ejtttq hoqrsssquq', 'ejtṭ hórsṣú'), ('ttt ttttq tttqtq rrrw', 'ttt ttṭ tṭṭ rrr̈')]:
        assert eng.render(typed) == want, (typed, eng.render(typed), want)
    # a key not yet whole waits, and so does a run of one consonant: a mark may still part it
    assert compile_profile.trace(eng, 'lqw') == [['l', '', 'l'], ['lq', '', 'lq'], ['lqw', '', 'lqw']]
    assert [x[1:] for x in compile_profile.trace(eng, 'tttq')] == [['', 't'], ['', 'tt'], ['', 'ttt'], ['t', 'tq']]


def test_whole_alphabet():
    c = profile.compiled(NOW)
    typed = {v['point'] for v in c['keys'].values()}
    for name in alphabet.POINTS:
        assert name in typed, f'{name} is not typed'
    assert set(c['segment']['doubling']) == set(c['segment']['bases']) - alphabet.VOWELS, 'a consonant is not long by doubling'
    long = {tuple(v['to']) for v in c['keys'].values() if v['long']}
    for v in c['keys'].values():                 # a vowel is long by its own key
        if v['to'][0] in alphabet.VOWELS and 'anchor' not in v['to']:
            assert tuple(v['to']) in long, f'{v["to"]} has no long key'
    assert sorted(c['languages']) == sorted(alphabet.SPEC['languages']), 'a language is not written in full'
    return len(alphabet.POINTS), len(c['languages'])


if __name__ == '__main__':
    test_current()
    test_sound()
    test_vectors()
    n, langs = test_whole_alphabet()
    print(f'the profiles hold: {", ".join(IDS)}; {NOW} types all {n} points and writes {langs} languages in full')
