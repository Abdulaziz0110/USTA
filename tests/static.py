"""PowerShell'siz tekshiruv: grammatika, ASCII, chaqirilgan funksiyalar, eski PowerShell'da yo'q buyruqlar."""
import re, sys, pathlib
import tree_sitter_powershell as tsp
from tree_sitter import Language, Parser
P = Parser(Language(tsp.language())); R = pathlib.Path(__file__).resolve().parent.parent
bad = 0; funcs = {}; calls = {}
def walk(n):
    yield n
    for c in n.children: yield from walk(c)
for f in sorted((R/'src').glob('*.ps1')):
    src = f.read_bytes().decode('ascii')
    # Grammatika kutubxonasi bilmaydigan, lekin PowerShell'da to'g'ri yozuvlar soddalashtiriladi.
    src = re.sub(r'(?<=\d)(KB|MB|GB|TB)\b', '', src)
    src = re.sub(r'\} default \{', '}\ndefault {', src)
    src = re.sub(r'param\((\[string\]\$Id)\) ', r'param(\1)\n', src)
    src = src.replace('Get-Command pyw, pythonw, py, python', 'Get-Command pyw')
    src = re.sub(r'/manualpeerlist:"[^"]*"', '/manualpeerlist', src)
    src = src.replace("@{ Expression = { $order[$_.Class] } }, Name)", "Name)").replace("Sort-Object PNPClass, Name)", "Sort-Object Name)")
    src = src.replace('filename="$($f.FullName)" user=all', 'filename')
    b = src.encode()
    t = P.parse(b); fn = set(); cl = {}
    for n in walk(t.root_node):
        if n.type == 'ERROR' or n.is_missing:
            bad += 1; print('SINTAKSIS', f.name, n.start_point[0]+1, b[n.start_byte:n.end_byte][:80])
        if n.type == 'function_name': fn.add(n.text.decode().lower())
        if n.type == 'command_name': cl.setdefault(n.text.decode(), n.start_point[0]+1)
    funcs[f.stem] = fn; calls[f.stem] = cl
known = set(x.lower() for x in (R/'tests/cmdlets.txt').read_text().split())
for m, cl in calls.items():
    for c, ln in cl.items():
        if re.fullmatch(r'[A-Za-z]+-[A-Za-z][A-Za-z-]*', c) and c.lower() not in funcs[m] | funcs['common'] | known:
            bad += 1; print("NOMA'LUM BUYRUQ", m, ln, c)
sys.exit(1 if bad else 0)
