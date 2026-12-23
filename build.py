#!/usr/bin/env python3
"""src/*.ps1 -> bitta dist/USTA.bat + version.json.   python3 build.py [versiya]"""
import hashlib, json, pathlib, re, sys
R = pathlib.Path(__file__).resolve().parent
ver = int(sys.argv[1]) if len(sys.argv) > 1 else 0
common = (R/'src/common.ps1').read_text(encoding='ascii')
common, n = re.subn(r'^\$UstaVersion = 0\b.*$', f'$UstaVersion = {ver}', common, flags=re.M)
assert n == 1
mods = ['common', 'menu'] + sorted(p.stem for p in (R/'src').glob('*.ps1') if p.stem not in ('common', 'menu'))
out = (R/'launcher.bat').read_text(encoding='ascii').rstrip() + '\n'
for m in mods:
    body = common if m == 'common' else (R/f'src/{m}.ps1').read_text(encoding='ascii')
    assert '#::' + 'MOD ' not in body, m
    out += f'#::MOD {m} ::#\n' + body.rstrip() + '\n'
out += '#::MOD END ::#\n'
data = re.sub(r'\r?\n', '\r\n', out).encode('ascii')
d = R/'dist'; d.mkdir(exist_ok=True)
(d/'USTA.bat').write_bytes(data)
notes = [l[2:].strip() for l in (R/'YANGILIK.md').read_text(encoding='ascii').splitlines() if l.startswith('- ')]
(d/'version.json').write_text(json.dumps({'version': ver, 'sha256': hashlib.sha256(data).hexdigest(), 'notes': notes}, indent=1))
print(f'USTA.bat v{ver}: {len(data)//1024} KB, {len(mods)} modul')
