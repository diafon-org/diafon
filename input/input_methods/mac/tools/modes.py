#!/usr/bin/env python3
"""The Mac input method's Info.plist with its input mode, and its name.

Diafon is one input mode, so the system's keyboard switching (the input
menu, the Globe key, Control-Space) chooses it like any keyboard. It is
switched on in System Settings → Keyboard → Input Sources. There are no
modes per language: no keyboard writes a language's spelling.

The mode's icon is drawn whole by tools/badge.swift (the system draws
nothing around an input method's icon): a filled frame with Diafon's mark
cut out of it, one colour, which the system tints for the highlight and the
dark menu bar.

Usage: modes.py <Info.plist template> <the app's Contents directory>
"""
import os
import plistlib
import subprocess
import sys

BASE = 'org.diafon.inputmethod.Diafon'
LABEL = {}


def modes():
    """-> [(mode id, name, language)]: Diafon itself. It belongs to no one language: 'mul'
    (ISO 639, multiple languages), so the system does not file it under English."""
    return [(f'{BASE}.universal', 'Diafon', 'mul')]


def main():
    template, contents = sys.argv[1], sys.argv[2]
    plist = plistlib.load(open(template, 'rb'))
    listed, icons = {}, []
    for k, (mid, name, lang) in enumerate(modes()):
        code = mid.rsplit('.', 1)[1]
        icon = f'Diafon-{code}'
        icons.append(icon + '=' + ('' if k == 0 else LABEL.get(code, code.upper())))
        listed[mid] = {
            'TISInputSourceID': mid, 'TISIntendedLanguage': lang, 'TISIconIsTemplate': True,
            'tsInputModeDefaultStateKey': k == 0, 'tsInputModeIsVisibleKey': True,
            'tsInputModePrimaryInScriptKey': k == 0, 'tsInputModeScriptKey': 'smRoman',
            'tsInputModeCharacterRepertoireKey': ['Latn'],
            'tsInputModeMenuIconFileKey': icon + '.pdf', 'tsInputModeAlternateMenuIconFileKey': icon + '.pdf',
            'tsInputModePaletteIconFileKey': icon + '.pdf',
        }
    plist['tsInputMethodIconFileKey'] = 'Diafon-universal.pdf'
    plist.pop('TISIconLabels', None)
    subprocess.run(['swift', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'badge.swift'),
                    os.path.join(contents, 'Resources')] + icons, check=True)
    plist['ComponentInputModeDict'] = {'tsInputModeListKey': listed,
                                       'tsVisibleInputModeOrderedArrayKey': [m[0] for m in modes()]}
    plistlib.dump(plist, open(os.path.join(contents, 'Info.plist'), 'wb'))
    lproj = os.path.join(contents, 'Resources', 'en.lproj')
    os.makedirs(lproj, exist_ok=True)
    with open(os.path.join(lproj, 'InfoPlist.strings'), 'w', encoding='utf-16') as f:
        f.write('"CFBundleName" = "Diafon";\n"CFBundleDisplayName" = "Diafon";\n')
        for mid, name, _ in modes():
            f.write(f'"{mid}" = "{name}";\n')
    print(f'{len(modes())} input mode: ' + ', '.join(m[1] for m in modes()))


if __name__ == '__main__':
    main()
