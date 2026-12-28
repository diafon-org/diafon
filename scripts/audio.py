"""The recordings of single sounds (data/audio/sources.yaml, files in docs/assets/audio/).

play(ipa) -> the play button for a sound that has a recording of its own, else ''.
A sound with a modifier (soft, aspirated, long, nasal) has none: the plain
sound's recording would say another sound than the letter. A sound with
no recording that names a close one (see) gets a greyed button that plays
nothing; under the pointer, or in focus, it says which sound is the closest.
credits() -> the authors and licences, for the Reference page.
"""
import html
import os
import unicodedata as ud
import yaml

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = os.path.join(ROOT, 'docs', 'assets', 'audio')
ICON = '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M5.5 3.5v9l7-4.5z"/></svg>'


def rows():
    return yaml.safe_load(open(os.path.join(ROOT, 'data', 'audio', 'sources.yaml')))


def sources():
    return [r for r in rows() if r['file'] and os.path.exists(os.path.join(FILES, r['file']))]


_BY = _SEE = None


def play(ipa):
    global _BY, _SEE
    if _BY is None:
        _BY = {ud.normalize('NFD', r['ipa']): r for r in sources()}
        _SEE = {ud.normalize('NFD', r['ipa']): r['see'] for r in rows() if r.get('see')}
    r = _BY.get(ud.normalize('NFD', ipa))
    if not r:
        see = _SEE.get(ud.normalize('NFD', ipa))
        near = _BY.get(ud.normalize('NFD', see)) if see else None
        if near:
            note = f'no recording; the closest is the {html.escape(near["name"])} /{html.escape(see)}/'
            return (f'<button class="play none" type="button" aria-disabled="true" aria-label="{note}">{ICON}</button>'
                    f'<span class="play-note" aria-hidden="true">{note}</span>')
        return ''
    return (f'<button class="play" type="button" data-audio="{html.escape(r["file"])}" '
            f'aria-label="Play the {html.escape(r["name"])}">{ICON}</button>')


def credits():
    by = {}
    for r in sources():
        who = r.get('author') or r['uploader']
        by.setdefault((r['license'], r.get('license_url')), {}).setdefault(who, []).append(r)
    out = ['<div class="credits" markdown="0">']
    for (lic, url), people in by.items():
        licence = f'<a href="{html.escape(url)}" target="_blank">{html.escape(lic)}</a>' if url else html.escape(lic)
        for who, rows in sorted(people.items(), key=lambda kv: -len(kv[1])):
            links = ' '.join(f'<a class="ug" href="{html.escape(r["source"])}" target="_blank">/{html.escape(r["ipa"])}/</a>'
                             for r in rows)
            out.append(f'<p><b>{html.escape(who)}</b>, {licence}: {links}</p>')
    out.append('</div>')
    return '\n'.join(out)
