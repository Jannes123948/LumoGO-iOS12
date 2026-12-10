"""Prüft, ob jeder `L("…")`-Schlüssel im String-Katalog steht (Xcode extrahiert `L()` nicht selbst).
Aufruf im Projektordner: python3 Tools/l10n_keys.py .
"""
import json, re, sys, pathlib
root = pathlib.Path(sys.argv[1])
def keys(cat):
    return set(json.load(open(cat, encoding='utf-8'))['strings'].keys())
pat = re.compile(r'\bL\("((?:[^"\\]|\\.)*)"')
def scan(dirs):
    found = {}
    for d in dirs:
        for f in (root / d).rglob('*.swift'):
            for m in pat.finditer(f.read_text(encoding='utf-8')):
                k = m.group(1).replace('\\"', '"').replace('\\n', '\n').replace('\\\\', '\\')
                found.setdefault(k, f.relative_to(root).as_posix())
    return found
app = keys(root / 'OsmNav/Resources/Localizable.xcstrings')
share = keys(root / 'LumoGoShare/Localizable.xcstrings')
for name, dirs, cat in [('APP', ['OsmNav', 'Shared'], app), ('SHARE', ['LumoGoShare', 'Shared'], share)]:
    miss = {k: f for k, f in scan(dirs).items() if k not in cat}
    print(f'== {name}: {len(miss)} fehlen')
    for k, f in sorted(miss.items(), key=lambda x: x[1]):
        print(f'{f}\t{k[:110]!r}')
