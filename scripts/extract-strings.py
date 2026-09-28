#!/usr/bin/env python3
"""Lists every English UI string OpenNotch can translate.

Usage: python3 scripts/extract-strings.py            # print the keys
       python3 scripts/extract-strings.py --check es # show keys missing from Resources/Localization/es.lproj

Keys are the English text itself. A string is picked up when it is a plain literal (no interpolation) inside a
Text/Label/Button/.help/TextField call, a title:/subtitle:/footer:/detail:/action:/help: argument, a PillPicker
option, a peek or notice, or a title in NotchCore. Strings with values use printf placeholders and loc(_:_:).
"""
import re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIT = r'"((?:[^"\\]|\\.)*)"'
CONTEXTS = [
    r'\bText\(' + LIT + r'\)', r'\bLabel\(' + LIT, r'\bButton\(' + LIT, r'\.help\(' + LIT + r'\)', r'\bTextField\(' + LIT,
    r'\b(?:title|subtitle|footer|detail|action|help|error|placeholder|message):\s*' + LIT,
    r'\btell\(' + LIT + r'\)', r'\bshowPeek\([^"]*' + LIT + r',\s*' + LIT,
    r'\bloc\(' + LIT,
]
OPTION = re.compile(r'\((?:[.\w]+|true|false|-?\d+|[A-Za-z.]+\.\w+), ' + LIT + r'\)')
TITLE_RETURN = re.compile(r'return ' + LIT)
DICTVALUE = re.compile(r'^\s*\.\w+:\s*' + LIT)
TERNARY = re.compile(r'\?\s*' + LIT + r'\s*:\s*' + LIT)
HELPER = re.compile(r'\b[a-z]\w*\("[a-z0-9.]+",\s*' + LIT + r'(?:,\s*' + LIT + r')?')
SECTION = re.compile(r'SettingsSection\(title: ' + LIT)
TUPLE = re.compile(r'\(' + LIT + r', "[a-z][a-z0-9.]*"\)')

def keep(text: str) -> bool:
    if '\\(' in text or not re.search(r'[A-Za-z]{2}', text): return False
    if re.fullmatch(r'[a-z0-9.]+', text): return False              # SF Symbol names
    if text.startswith(('opennotch://', 'http', 'com.', '/', '~')): return False
    return True

def keys() -> list[str]:
    found: set[str] = set()
    for path in sorted((ROOT / 'Sources').rglob('*.swift')):
        if path.name in ('NativeGallery.swift',): continue
        core = 'NotchCore' in path.parts
        for line in path.read_text().splitlines():
            if line.strip().startswith('//') or line.strip().startswith('///'): continue
            for pattern in CONTEXTS:
                for match in re.finditer(pattern, line):
                    found.update(g for g in match.groups() if g)
            if 'options:' in line:
                found.update(m.group(1) for m in OPTION.finditer(line))
            found.update(m.group(1) for m in TUPLE.finditer(line))
            found.update(g for m in HELPER.finditer(line) for g in m.groups() if g)
            if 'descriptions' in path.name or path.name == 'SettingsView.swift':
                found.update(g for m in DICTVALUE.finditer(line) for g in m.groups() if g)
            if any(w in line for w in ('Text(', 'title:', 'subtitle:', 'footer:', 'tell(', 'help', 'Label(')):
                for m in TERNARY.finditer(line): found.update(g for g in m.groups() if g)
            if core and 'return "' in line:
                found.update(m.group(1) for m in TITLE_RETURN.finditer(line))
    # Titles built from a case name (Module, accent, activity transition...).
    found.update(['Dashboard', 'Media', 'Calendar', 'Notes', 'Pomodoro', 'Health', 'Weather', 'Shelf', 'Bluetooth', 'Translation',
                  'Notch', 'Info', 'Mint', 'Sky', 'Rose', 'Amber', 'Lavender', 'Fade', 'Slide', 'Scale', 'Flip'])
    return sorted(k for k in found if keep(k))

def strings_file(lang: str) -> dict[str, str]:
    path = ROOT / 'Resources' / 'Localization' / f'{lang}.lproj' / 'Localizable.strings'
    table = {}
    if path.exists():
        for match in re.finditer(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";', path.read_text(), re.M):
            table[match.group(1)] = match.group(2)
    return table

if __name__ == '__main__':
    all_keys = keys()
    if len(sys.argv) > 2 and sys.argv[1] == '--check':
        have = strings_file(sys.argv[2])
        missing = [k for k in all_keys if k not in have]
        print(f'{sys.argv[2]}: {len(all_keys) - len(missing)} of {len(all_keys)} translated')
        for k in missing: print(k)
    else:
        print('\n'.join(all_keys))
