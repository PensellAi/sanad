// يرسل رسائل صاحب التطبيق، ومواعيد إشعارات نسخة الويب التي حان وقتها.
// يشغّله .github/workflows/notifications.yml كل ربع ساعة. السجل علني: لا نطبع أرقام أجهزة ولا نصوص رسائل.
import { createSign } from 'node:crypto';
import { readFileSync } from 'node:fs';

const secret = process.env.FIREBASE_SERVICE_ACCOUNT;
if (!secret) {
  console.log('::notice::لا يوجد FIREBASE_SERVICE_ACCOUNT في أسرار المشروع، فلن تُرسل أي إشعارات.');
  process.exit(0);
}
const account = JSON.parse(secret), project = account.project_id;
const TOKENS = process.env.TOKEN_URL || 'https://oauth2.googleapis.com/token'; // العناوين تتغير في الاختبار فقط
const DB = `${process.env.FIRESTORE_URL || 'https://firestore.googleapis.com'}/v1/projects/${project}/databases/(default)/documents`;
const FCM = `${process.env.FCM_URL || 'https://fcm.googleapis.com'}/v1/projects/${project}/messages:send`;
const LATE = 3 * 3600e3; // موعد فات بأكثر من كده لا معنى له
const messages = JSON.parse(readFileSync(new URL('../assets/messages.json', import.meta.url), 'utf8'));
const now = Date.now();

async function call(url, body) {
  for (let attempt = 1; ; attempt++) {
    const res = await fetch(url, {
      method: 'POST', signal: AbortSignal.timeout(20000),
      headers: { 'Content-Type': 'application/json', ...(access && { Authorization: `Bearer ${access}` }) },
      body: JSON.stringify(body)
    }).catch(() => null);
    if (res && (res.status < 500 && res.status !== 429 || attempt === 3)) return { status: res.status, data: await res.json().catch(() => ({})) };
    if (attempt === 3) return { status: 0, data: {} };
    await new Promise(done => setTimeout(done, 1000 * attempt * attempt));
  }
}
const need = ({ status, data }, what) => { if (status !== 200) throw new Error(`${what}: ${status}`); return data; };

let access = '';
{
  const part = x => Buffer.from(JSON.stringify(x)).toString('base64url'), t = Math.floor(now / 1000);
  const claim = `${part({ alg: 'RS256', typ: 'JWT' })}.${part({
    iss: account.client_email, aud: 'https://oauth2.googleapis.com/token', iat: t, exp: t + 3600,
    scope: 'https://www.googleapis.com/auth/datastore https://www.googleapis.com/auth/firebase.messaging'
  })}`;
  const signature = createSign('RSA-SHA256').update(claim).sign(account.private_key).toString('base64url');
  access = need(await call(TOKENS, { grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${claim}.${signature}` }), 'sign in').access_token;
}

const query = async q => need(await call(`${DB}:runQuery`, { structuredQuery: q }), 'query').filter(r => r.document).map(r => r.document);
const where = (field, op, value) => ({ fieldFilter: { field: { fieldPath: field }, op, value } });
// لا نكتب لو تغيّر المستند بعد قراءته (تشغيلان معاً، أو المستخدم فتح الموقع الآن)
const write = (w, d, guard) => call(`${DB}:commit`, { writes: [{ ...w, ...(guard && { currentDocument: { updateTime: d.updateTime } }) }] });
const update = (d, fields, guard = true) => write({ update: { name: d.name, fields }, updateMask: { fieldPaths: Object.keys(fields) } }, d, guard);
const tokenOf = d => decodeURIComponent(d.name.split('/').pop());

async function sendWeb(d, data) {
  const { status } = await call(FCM, { message: { token: tokenOf(d), data, webpush: { headers: { Urgency: 'high', TTL: String(LATE / 1000) } } } });
  if (status === 404) await write({ delete: d.name }, d, false); // المستخدم ألغى الإشعارات أو حذف الموقع
  return status === 200;
}
async function each(list, job) { // ٢٠ في نفس الوقت
  const queue = [...list]; let ok = 0;
  await Promise.all(Array.from({ length: 20 }, async () => { while (queue.length) if (await job(queue.shift())) ok++; }));
  return ok;
}

// ١) رسائل صاحب التطبيق. نعلّمها «اتبعتت» قبل الإرسال: رسالة ناقصة أهون من رسالة تتكرر.
for (const d of await query({ from: [{ collectionId: 'broadcasts' }], where: where('sent', 'EQUAL', { booleanValue: false }), limit: 5 })) {
  if ((await update(d, { sent: { booleanValue: true } })).status !== 200) continue;
  const finish = text => update(d, { result: { stringValue: text } }, false);
  if (now - Date.parse(d.fields.createdAt.timestampValue) > 24 * 3600e3) { await finish('عدّى عليها يوم وما اتبعتتش'); continue; }
  const title = d.fields.title.stringValue, body = d.fields.body.stringValue;
  const android = await call(FCM, { message: { topic: 'members', notification: { title, body }, android: { priority: 'HIGH' } } });
  let web = 0, last = null;
  do {
    const page = await query({
      from: [{ collectionId: 'push_tokens' }], orderBy: [{ field: { fieldPath: '__name__' } }], limit: 500,
      ...(last && { startAt: { values: [{ referenceValue: last }], before: false } })
    });
    web += await each(page, t => sendWeb(t, { title, body, kind: 'news' }));
    last = page.length === 500 ? page.at(-1).name : null;
  } while (last);
  await finish(`${android.status === 200 ? 'اتبعتت للأندرويد' : 'الأندرويد فشل'}، ووصلت لـ ${web} جهاز آيفون وويب`);
  console.log(`broadcast: android ${android.status}, web ${web}`);
}

// ٢) تذكير الورد والاختبار المفاجئ لنسخة الويب
let sent = 0, skipped = 0, due;
do {
  due = await query({
    from: [{ collectionId: 'push_tokens' }], limit: 500,
    where: where('nextAt', 'LESS_THAN_OR_EQUAL', { timestampValue: new Date(now).toISOString() })
  });
  sent += await each(due, async d => {
    const all = (d.fields.agenda?.stringValue || '').split(',').filter(Boolean).map(x => x.split(':'));
    const next = all.filter(x => +x[0] > now), last = all.filter(x => +x[0] <= now).at(-1);
    const saved = await update(d, {
      agenda: { stringValue: next.map(x => x.join(':')).join(',') },
      nextAt: next.length ? { timestampValue: new Date(+next[0][0]).toISOString() } : { nullValue: null }
    });
    if (saved.status !== 200) skipped++;
    const list = last && messages[last[1]];
    if (saved.status !== 200 || !Array.isArray(list) || now - last[0] > LATE) return false;
    const m = list[(+last[2] || 0) % list.length];
    return m && sendWeb(d, { title: m.title, body: m.quote ? `﴿${m.quote}﴾ [${m.ref}]\n${m.body}` : m.body, kind: last[1] });
  });
} while (due.length === 500 && !skipped); // ما لم يُحفظ يرجع في نفس القائمة: نتركه للمرة القادمة
console.log(`reminders sent: ${sent}, left for next time: ${skipped}`);
