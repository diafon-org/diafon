# Language data

Two layers, strictly separated:

- `languages/<code>.yaml`, **metadata only**: what each language contrasts,
  per the standard descriptive literature. No system analysis in here.
- `mapping.yaml`, **the mapping**: phoneme → point (`script.yaml` names the
  points, each a letter and its marks), the explicit,
  reviewable layer between the metadata and everything generated. Global map
  plus per-language `overrides`, reviewed within-language `merges`, and the
  per-language `review` state: not reviewed, or reviewed (checked against
  the sources).

`scripts/mapping.py` validates the mapping (full coverage; no two sounds of
a language on one point outside `merges`) and `scripts/gen_master.py` renders the master
tables (`docs/.include/master-tables.html`, shown by `docs/reference.md`): the
universal table plus every language's own table, each stamped with its
review state.

## Schema

```yaml
code: hu              # ISO 639-1
name: Hungarian
speakers: {native: 13, total: 13}   # millions, rough 2025 estimates
geminates: true       # only where consonant length is contrastive
tones:                # only where the language is tonal:
  1: high             # tone number -> standard contour, from the vocabulary below
consonants:           # the phonemes the language contrasts, as IPA
  p: M                # value = coarse frequency, see below
vowels:
  ɒ: L
about: Old Babylonian …   # only where the reading is one of several: which one the table gives, and
                      #   what is not agreed on; shown above the language's table
notes:                # only where a sound needs a word in the language's table
  ʎ: Written ly …     # IPA -> a line shown under its reading
```

## Frequency sizes

Per-phoneme T-shirt sizing of how often the phoneme occurs in running text:

- **L**: among the language's most frequent phonemes
- **M**: ordinary
- **S**: notably infrequent
- **X**: marginal: loanword-only, interjection-only, or recessive /
  dialect-restricted (Spanish ʎ, French ɑ, Korean ø y)

## Standard tone vocabulary

Every tonal language writes its tones with one canonical contour set, and a
tone number means the same contour in every language (data/script.yaml
`tones`; Mandarin's own numbers kept); the script writes each as a sign after
the syllable:

| Number | Contour | Sign |
|---|---|---|
| 1 | high | ˉ |
| 2 | rising | ˊ |
| 3 | dipping | ˇ |
| 4 | falling | ˋ |
| 5 | mid | (unmarked) |
| 6 | low | ˍ |
| 7 | glottal-rising | ˜ |
| 8 | glottal-low | ˀ |

The contours:

| Contour | Chao letters | Shape |
|---|---|---|
| `high` | ˥ | level, high register |
| `mid` | ˧ | level, mid register |
| `low` | ˨ / ˨˩ | level or falling, low register |
| `rising` | ˧˥ | rises |
| `falling` | ˥˩ | falls |
| `dipping` | ˨˩˦ | falls then rises |
| `glottal-` prefix | ◌ˀ | the contour with glottalization (Vietnamese ngã, nặng) |

A language with more tones than this vocabulary extends the table here, not
its own file.

## Sources and confidence

- **Inventories** follow the standard descriptive literature: the *Journal of
  the IPA*'s "Illustrations of the IPA" series, standard reference
  phonologies and grammars per language, with PHOIBLE and the per-language
  phonology overviews (Wikipedia's tertiary summaries of the above) as
  cross-checks. Each file was reviewed language by language against these.
- **Frequency sizes** are coarse editorial estimates informed by
  per-language phoneme frequency studies where available and typological
  judgment otherwise.
- **Speaker numbers** are rough 2025 estimates of the Ethnologue /
  encyclopedic ballpark, in millions. Statistics sum **native** counts;
  totals double-count multilingual people.

Phonemes are listed as the language's own contrastive units under the
mainstream analysis (allophones excluded); long vowels are listed as
segments, contrastive consonant length is the `geminates` flag; glides j/w
appear under consonants as is conventional. Where mainstream analyses
disagree (e.g. English diphthongs, Polish nasal vowels), the file follows
the majority description, and the Diafon mapping layer, not this data,
is where system-specific analysis happens.

The lexicon layer, word-level tables above the stages, is described in
data/lexicon/README.md.
