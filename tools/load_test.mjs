// اختبار تحميل: مستخدمون وهميون يعملون نفس عمليات الموقع والتطبيق، على محاكي Firestore المحلي وبنفس firestore.rules.
// لا يلمس قاعدة البيانات الحقيقية أبداً.
//   npx firebase-tools emulators:exec --only firestore --project sanadquran-c88e9 "node tools/load_test.mjs 1000"
const USERS = Number(process.argv[2] || 1000);
const RAMP_MS = Number(process.argv[3] ?? 5000); // خلال كام ملي ثانية يدخل كل المستخدمين. 0 = كلهم في نفس اللحظة
const HOST = process.env.FIRESTORE_EMULATOR_HOST;
if (!HOST) { console.error('شغّله من خلال المحاكي فقط (السطر في أول الملف).'); process.exit(1); }

const DB = 'projects/sanadquran-c88e9/databases/(default)';
const API = `http://${HOST}/v1/${DB}/documents`;
const month = new Date().toISOString().slice(0, 7);
const b64 = o => Buffer.from(JSON.stringify(o)).toString('base64url');
const sleep = ms => new Promise(done => setTimeout(done, ms));
const int = n => ({ integerValue: String(n) }), str = s => ({ stringValue: s });
const serverTime = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });

const stats = {}; // اسم العملية -> { ms: [], errors: {} }
let reads = 0, writes = 0;
async function call(token, name, path, body) {
  const s = stats[name] ||= { ms: [], errors: {} }, start = performance.now();
  try {
    const res = await fetch(API + path, {
      method: body ? 'POST' : 'GET', signal: AbortSignal.timeout(30000),
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' }, body: body && JSON.stringify(body)
    });
    const json = await res.json().catch(() => null);
    if (!res.ok && res.status !== 404) throw new Error(`${res.status} ${(json?.error || json?.[0]?.error)?.status || ''}`);
    s.ms.push(performance.now() - start);
    return res.status === 404 ? null : json;
  } catch (e) {
    const why = e.name === 'TimeoutError' ? 'timeout' : e.cause?.code || e.message;
    s.errors[why] = (s.errors[why] || 0) + 1;
    throw e;
  }
}

async function user(i) {
  const uid = `load${i}`, now = Math.floor(Date.now() / 1000);
  const token = `${b64({ alg: 'none', typ: 'JWT' })}.${b64({ iss: 'https://securetoken.google.com/sanadquran-c88e9', aud: 'sanadquran-c88e9', sub: uid, user_id: uid, auth_time: now, iat: now, exp: now + 3600, email: `${uid}@t.test`, email_verified: true, firebase: { sign_in_provider: 'google.com', identities: {} } })}.`;
  const get = async (name, path) => { reads++; return call(token, name, path); };
  const commit = async (name, ...list) => { writes += list.length; return call(token, name, ':commit', { writes: list }); };
  const query = async (name, path, body) => { const r = await call(token, name, `${path}:runQuery`, { structuredQuery: body }); const n = r.filter(x => x.document).length; reads += Math.max(1, n); return n; };
  const doc = path => `${DB}/documents/${path}`, board = doc(`leaderboards_v2/${month}/users/${uid}`);
  const profile = ayahs => ({ update: { name: doc(`users/${uid}`), fields: { email: str(`${uid}@t.test`), chunkIdx: int(ayahs), stats: { mapValue: { fields: { memorized: str('6222-6236'), ayahsMemorized: int(ayahs) } } } } }, updateTransforms: [serverTime('updatedAt')] });

  // أول دخول
  await get('قراءة الملف', `/users/${uid}`);
  await commit('إنشاء الملف', profile(0));
  const code = `SANAD-${String(i).padStart(8, '0')}`;
  await get('كود الدعوة', `/ref_codes/${code}`);
  await commit('كود الدعوة', { update: { name: doc(`ref_codes/${code}`), fields: { uid: str(uid) } }, currentDocument: { exists: false } });
  // نقطة الفتح اليومي
  await get('نقطة الفتح', `/leaderboards_v2/${month}/users/${uid}`);
  await commit('نقطة الفتح', { update: { name: board, fields: { username: str(`مستخدم ${i}`), monthlyPoints: int(1), completedWirds: int(0), verifiedReferrals: int(0), wirdsToday: int(0) } }, updateTransforms: [serverTime('lastOpenAt')], currentDocument: { exists: false } });
  await query('الدعوات', '', { from: [{ collectionId: 'referral_claims' }], where: { compositeFilter: { op: 'AND', filters: [
    { fieldFilter: { field: { fieldPath: 'inviterUid' }, op: 'EQUAL', value: str(uid) } }, { fieldFilter: { field: { fieldPath: 'credited' }, op: 'EQUAL', value: { booleanValue: false } } }] } }, limit: 10 });
  // ورد
  await get('إتمام ورد', `/leaderboards_v2/${month}/users/${uid}`);
  await commit('إتمام ورد', { update: { name: board, fields: { monthlyPoints: int(2), completedWirds: int(1), wirdsToday: int(1) } }, updateMask: { fieldPaths: ['monthlyPoints', 'completedWirds', 'wirdsToday'] }, updateTransforms: [serverTime('lastWirdAt')], currentDocument: { exists: true } });
  await commit('حفظ التقدم', profile(4));
  // الترتيب
  const rows = await query('الترتيب', `/leaderboards_v2/${month}`, { from: [{ collectionId: 'users' }], orderBy: [{ field: { fieldPath: 'monthlyPoints' }, direction: 'DESCENDING' }], limit: 20 });
  if (rows > 20) throw new Error('board returned more than 20');
  reads++; // العدّ: قراءة واحدة لكل ألف مستخدم
  await call(token, 'ترتيبي', `/leaderboards_v2/${month}:runAggregationQuery`, { structuredAggregationQuery: { aggregations: [{ alias: 'n', count: {} }], structuredQuery: { from: [{ collectionId: 'users' }], where: { fieldFilter: { field: { fieldPath: 'monthlyPoints' }, op: 'GREATER_THAN', value: int(2) } } } } });
}

const start = performance.now();
const done = await Promise.allSettled(Array.from({ length: USERS }, async (_, i) => { await sleep(i * RAMP_MS / USERS); await user(i); }));
const seconds = (performance.now() - start) / 1000, failed = done.filter(d => d.status === 'rejected');
const at = (list, p) => list.length ? Math.round(list.sort((a, b) => a - b)[Math.min(list.length - 1, Math.floor(list.length * p))]) : 0;
console.log(`\n${USERS} مستخدم خلال ${RAMP_MS / 1000} ث | نجح ${USERS - failed.length} | فشل ${failed.length} | ${seconds.toFixed(1)} ث`);
console.table(Object.fromEntries(Object.entries(stats).map(([name, s]) => [name, { طلبات: s.ms.length, 'نصفهم أقل من ms': at(s.ms, 0.5), '95% أقل من ms': at(s.ms, 0.95), أخطاء: JSON.stringify(s.errors) }])));
console.log(`لكل مستخدم: ${(reads / USERS).toFixed(1)} قراءة، ${(writes / USERS).toFixed(1)} كتابة`);
console.log(`باقة Firebase المجانية (50,000 قراءة و 20,000 كتابة في اليوم) تكفي حوالي ${Math.floor(Math.min(50000 / (reads / USERS), 20000 / (writes / USERS)))} مستخدم جديد في اليوم`);
if (failed.length) { console.log('أول خطأ:', failed[0].reason.message); process.exitCode = 1; }
