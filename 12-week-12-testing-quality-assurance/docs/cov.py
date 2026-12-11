"""Ringkas coverage/lcov.info: total, per fitur, dan file dengan cakupan terendah."""
import sys, collections
def load(path):
    files = {}; cur = None
    for line in open(path, encoding='utf-8'):
        if line.startswith('SF:'):
            cur = line[3:].strip().replace('\\', '/'); files[cur] = [0, 0]
        elif line.startswith('DA:'):
            files[cur][1] += 1; files[cur][0] += int(line.split(',')[1]) > 0
    return files
f = load(sys.argv[1])
pct = lambda h, t: f'{100*h/t:.1f} %' if t else '-'
h = sum(v[0] for v in f.values()); t = sum(v[1] for v in f.values())
print(f'Total: **{h}/{t} baris = {pct(h,t)}**\n')
feat = collections.defaultdict(lambda: [0, 0])
for k, (a, b) in f.items():
    parts = k.split('/')
    key = parts[2] if parts[1] == 'features' else 'lain-lain (core, data, pages, router, main)'
    feat[key][0] += a; feat[key][1] += b
print('| Bagian | Baris tercakup | Cakupan |\n| --- | ---: | ---: |')
for k, (a, b) in sorted(feat.items()):
    print(f'| {k} | {a}/{b} | {pct(a,b)} |')
print('\nFitur catatan per file:\n\n| File | Cakupan |\n| --- | ---: |')
for k, (a, b) in sorted(f.items()):
    if '/notes/' in k or k.endswith('db.dart'):
        print(f'| `{k.split("lib/")[-1]}` | {pct(a,b)} ({a}/{b}) |')
print('\nCakupan terendah (bukan fitur catatan):\n\n| File | Cakupan |\n| --- | ---: |')
for k, (a, b) in sorted(f.items(), key=lambda x: x[1][0]/max(x[1][1],1))[:8]:
    if '/notes/' not in k:
        print(f'| `{k.split("lib/")[-1]}` | {pct(a,b)} ({a}/{b}) |')
