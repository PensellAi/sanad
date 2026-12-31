"""assets/quran/short-v1.json: السور ٧٨-١١٤ وأسماء كل السور، من quran-v1.json نفسه بدون أي تغيير في النص.
الموقع يفتح بها أول ورد بسرعة، وينزّل المصحف كله بعدها."""
import json
q = json.load(open('assets/quran/quran-v1.json', encoding='utf-8'))
out = {'source': q['source'], 'page': q['page'], 'names': [s['name'] for s in q['surahs']], 'from': 78, 'surahs': [s['ayahs'] for s in q['surahs'][77:]]}
json.dump(out, open('assets/quran/short-v1.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
