// فحص كل ما يعتمد عليه سند. تستخدمه صفحة health.html، و GitHub Actions كل ساعة (health.yml).
const SITE = 'https://pensellai.github.io/sanad/';
const inBrowser = typeof document !== 'undefined';

async function get(url, options = {}) {
  let error;
  for (let attempt = 0; attempt < 3; attempt++) {
    if (attempt) await new Promise(done => setTimeout(done, 2000 * attempt));
    try {
      const res = await fetch(url, { cache: 'no-store', signal: AbortSignal.timeout(15000), ...options });
      if (res.status < 500) return res;
      error = new Error(`HTTP ${res.status}`);
    } catch (e) { error = e; }
  }
  throw error;
}
const must = (ok, why) => { if (!ok) throw new Error(why); };

export const checks = [
  ['الموقع', async () => {
    const res = await get(SITE);
    must(res.ok && (await res.text()).includes('id="reciteView"'), `HTTP ${res.status}`);
  }],
  ['نص القرآن', async () => {
    const quran = await (await get(SITE + 'assets/quran/quran-v1.json')).json();
    const ayahs = quran.surahs.reduce((n, s) => n + s.ayahs.length, 0);
    must(ayahs === 6236, `${ayahs} ayahs`);
  }],
  ['صفحات المصحف', async () => {
    const { pages } = await (await get(SITE + 'assets/quran/mushaf-v1.json')).json();
    must(pages.length === 604, `${pages.length} pages`);
    await Promise.all([1, 302, 604].map(async p => {
      const res = await get(`${SITE}assets/mushaf/p${p}.ttf`, { method: 'HEAD' });
      must(res.ok, `p${p} HTTP ${res.status}`);
    }));
  }],
  ['صوت التلاوة', async () => {
    // من المتصفح لا نستطيع قراءة الرد من موقع آخر، فيكفي أنه وصل
    const res = await get('https://cdn.islamic.network/quran/audio/128/ar.alafasy/1.mp3', inBrowser ? { mode: 'no-cors' } : { method: 'HEAD' });
    must(res.ok || res.type === 'opaque', `HTTP ${res.status}`);
  }],
  ['أصوات باقي القرّاء', async () => {
    const all = ['128/ar.husary', '128/ar.minshawi', '64/ar.abdulbasitmurattal', '128/ar.mahermuaiqly', '64/ar.abdurrahmaansudais', '128/ar.shaatree'];
    await Promise.all(all.map(async r => {
      const res = await get(`https://cdn.islamic.network/quran/audio/${r}/1.mp3`, inBrowser ? { mode: 'no-cors' } : { method: 'HEAD' });
      must(res.ok || res.type === 'opaque', `${r} HTTP ${res.status}`);
    }));
  }],
  ['صوت التلاوة (السيرفر البديل)', async () => {
    const res = await get('https://verses.quran.com/Alafasy/mp3/001001.mp3', { method: 'HEAD' });
    must(res.ok, `HTTP ${res.status}`);
  }],
  ['قاعدة البيانات', async () => {
    // بدون حساب، الرد السليم هو الرفض (403). أما 429 فمعناه أن الباقة اليومية خلصت.
    const res = await get('https://firestore.googleapis.com/v1/projects/sanadquran-c88e9/databases/(default)/documents/users/health-check');
    must(res.status === 403, `HTTP ${res.status}`);
  }],
  ['تسجيل الدخول', async () => {
    // طلب فارغ: الرد السليم 400. أي رد غيره يعني أن الخدمة واقفة أو المفتاح مقفول.
    const res = await get('https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=AIzaSyBIR7mk2uQiElgXSCsMuGHQUalLSgPe4mI', {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}'
    });
    must(res.status === 400, `HTTP ${res.status}`);
  }],
];

export async function run(report) {
  const results = await Promise.all(checks.map(async ([name, check]) => {
    const start = Date.now();
    let error = '';
    try { await check(); } catch (e) { error = e.message || String(e); }
    const result = { name, ok: !error, error, ms: Date.now() - start };
    report?.(result);
    return result;
  }));
  return results.every(r => r.ok);
}

if (!inBrowser) {
  const ok = await run(r => console.log(`${r.ok ? 'OK  ' : 'FAIL'} ${r.name} (${r.ms}ms) ${r.error}`));
  process.exit(ok ? 0 : 1);
}
