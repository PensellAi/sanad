"""يقسم المصحف كله إلى أوراد: python3 tools/make_wirds.py

كل ورد من سورة واحدة، وصفحة واحدة، وجزء واحد، وآياته كاملة، وطوله من سطرين لأربعة من سطور المصحف (الأقرب لثلاثة).
الاستثناء الوحيد ما لا يمكن غيره: آية أطول من ٤ سطور تبقى وحدها، وسورة نصيبها من الصفحة أقل من سطرين تبقى وحدها.
الناتج حرف لكل ورد (عدد آياته، أساس 36)، ويُكتب في lib/models/wird_split.dart و index.html.
"""
import json, re, sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
pages = json.loads((root / 'assets/quran/mushaf-v1.json').read_text('utf-8'))['pages']
quran = json.loads((root / 'assets/quran/quran-v1.json').read_text('utf-8'))

lines, page_of, ayah = {}, {}, 1  # الطول بجزء من ألف من السطر
for number, page in enumerate(pages, 1):
    for line in page[1:]:
        if line[0] in '#*':
            continue
        tokens = line.replace('=', '', 1).split(' ')
        for t in tokens:
            lines[ayah] = lines.get(ayah, 0) + 1000 / len(tokens)
            page_of.setdefault(ayah, number)
            assert page_of[ayah] == number, f'ayah {ayah} on two pages'
            if t[0] == '|':
                ayah += 1

breaks, n = set(quran['juz']), 1
for surah in quran['surahs']:
    breaks.add(n)
    n += len(surah['ayahs'])
assert n == ayah == 6237
breaks |= {a for a in range(2, n) if page_of[a] != page_of[a - 1]} | {n}


def cost(size):
    outside = max(0, 2000 - size) + max(0, size - 4000)
    return outside * 10 + (min(max(size, 2000), 4000) - 3000) ** 2 / 1000


def split(first, end):
    best = {end: (0, None)}
    for a in range(end - 1, first - 1, -1):
        size, options = 0, []
        for b in range(a + 1, end + 1):
            size += lines[b - 1]
            options.append((cost(size) + best[b][0], b))
        best[a] = min(options)
    out = []
    while first < end:
        out.append((first, best[first][1]))
        first = best[first][1]
    return out


wirds, starts = [], sorted(breaks)
for first, end in zip(starts, starts[1:]):
    wirds += split(first, end)
sizes = ''.join('0123456789abcdefghijklmnopqrstuvwxyz'[b - a] for a, b in wirds)

for name, pattern in (('lib/models/wird_split.dart', r"(const wirdSizes = ')[^']*(')"), ('index.html', r"(const WIRD_SIZES = ')[^']*(')")):
    path = root / name
    text, found = re.subn(pattern, lambda m: m[1] + sizes + m[2], path.read_text('utf-8'))
    assert found == 1, name
    path.write_text(text, 'utf-8')

if '-v' in sys.argv:
    from collections import Counter
    size = lambda w: sum(lines[a] for a in range(*w)) / 1000
    print(len(wirds), 'wirds', sorted(Counter(round(size(w) * 2) / 2 for w in wirds).items()))
    per = Counter(page_of[a] for a, _ in wirds)
    print('wirds per page', sorted(Counter(per.values()).items()))
    print('short', sum(size(w) < 1.999 for w in wirds), 'long', sum(size(w) > 4.001 for w in wirds), 'long with many ayahs', [(w, round(size(w), 1)) for w in wirds if size(w) > 4.001 and w[1] - w[0] > 1][:40])
    print('short but not a whole group', [(w, page_of[w[0]], round(size(w), 2)) for w in wirds if size(w) < 1.999 and not (w[0] in breaks and w[1] in breaks)][:60])
    print('short whole', [(w, page_of[w[0]], round(size(w), 2)) for w in wirds if size(w) < 1.999 and w[0] in breaks and w[1] in breaks][:60])
    for p in (283, 591, 596, 602, 603, 604): print(p, [(w, round(size(w), 1)) for w in wirds if page_of[w[0]] == p])
