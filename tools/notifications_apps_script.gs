// نفس شغل send_notifications.mjs، لكن على Google Apps Script: يعمل كل ٥ دقائق في موعده.
// مواعيد GitHub للمشاريع المجانية تتأخر ساعات، فبقي هناك كاحتياطي. تشغيل الاثنين معاً لا يكرر إشعاراً.
// التركيب: script.google.com ← مشروع جديد ← الصق الملف ← إعدادات المشروع ← خصائص النص البرمجي:
//   SERVICE_ACCOUNT = محتوى ملف مفتاح Firebase كله (لا يُكتب هنا أبداً) ← شغّل setup مرة واحدة.
const SITE = 'https://pensellai.github.io/sanad/';
const LATE = 3 * 3600e3;

function setup() {
  tick(); // خطأ في المفتاح يظهر هنا قبل ضبط الموعد
  ScriptApp.getProjectTriggers().filter(t => t.getHandlerFunction() === 'tick').forEach(t => ScriptApp.deleteTrigger(t));
  ScriptApp.newTrigger('tick').timeBased().everyMinutes(5).create();
  console.log('تمام! الإشعارات هتتبعت كل ٥ دقايق.');
}

function tick() {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(1000)) return;
  try { run_(); } finally { lock.releaseLock(); }
}

function run_() {
  const saved = PropertiesService.getScriptProperties().getProperty('SERVICE_ACCOUNT');
  if (!saved) throw new Error('ناقص SERVICE_ACCOUNT في خصائص النص البرمجي');
  const account = JSON.parse(saved), now = Date.now(), headers = { Authorization: 'Bearer ' + token_(account) };
  const DB = `https://firestore.googleapis.com/v1/projects/${account.project_id}/databases/(default)/documents`;
  const FCM = `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`;

  const post = (url, body) => ({ url, method: 'post', contentType: 'application/json', headers, payload: JSON.stringify(body), muteHttpExceptions: true });
  const all = requests => { // ٥٠ في نفس الوقت
    const out = [];
    for (let i = 0; i < requests.length; i += 50) out.push(...UrlFetchApp.fetchAll(requests.slice(i, i + 50)));
    return out.map(r => r.getResponseCode());
  };
  const query = q => {
    const res = UrlFetchApp.fetch(DB + ':runQuery', post('', { structuredQuery: q }));
    if (res.getResponseCode() !== 200) throw new Error('query: ' + res.getResponseCode());
    return JSON.parse(res.getContentText()).filter(r => r.document).map(r => r.document);
  };
  const where = (path, op, value) => ({ fieldFilter: { field: { fieldPath: path }, op, value } });
  // لا نكتب لو تغيّر المستند بعد قراءته (GitHub أرسله، أو المستخدم فتح الموقع الآن)
  const update = (d, fields, guard = true) => post(DB + ':commit', { writes: [{
    update: { name: d.name, fields }, updateMask: { fieldPaths: Object.keys(fields) }, ...(guard && { currentDocument: { updateTime: d.updateTime } })
  }] });
  const sendWeb = list => { // [[مستند الجهاز، الرسالة]]
    const codes = all(list.map(([d, data]) => post(FCM, { message: {
      token: decodeURIComponent(d.name.split('/').pop()), data, webpush: { headers: { Urgency: 'high', TTL: String(LATE / 1000) } }
    } })));
    all(list.filter((_, i) => codes[i] === 404).map(([d]) => post(DB + ':commit', { writes: [{ delete: d.name }] }))); // ألغى الإشعارات
    return codes.filter(c => c === 200).length;
  };

  // ١) رسائل صاحب التطبيق
  for (const d of query({ from: [{ collectionId: 'broadcasts' }], where: where('sent', 'EQUAL', { booleanValue: false }), limit: 5 })) {
    if (all([update(d, { sent: { booleanValue: true } })])[0] !== 200) continue;
    const finish = text => all([update(d, { result: { stringValue: text } }, false)]);
    if (now - Date.parse(d.fields.createdAt.timestampValue) > 24 * 3600e3) { finish('عدّى عليها يوم وما اتبعتتش'); continue; }
    const title = d.fields.title.stringValue, body = d.fields.body.stringValue;
    const [android] = all([post(FCM, { message: { topic: 'members', notification: { title, body }, android: { priority: 'HIGH' } } })]);
    let web = 0, last = null;
    do {
      const page = query({
        from: [{ collectionId: 'push_tokens' }], orderBy: [{ field: { fieldPath: '__name__' } }], limit: 500,
        ...(last && { startAt: { values: [{ referenceValue: last }], before: false } })
      });
      web += sendWeb(page.map(t => [t, { title, body, kind: 'news' }]));
      last = page.length === 500 ? page[499].name : null;
    } while (last);
    finish(`${android === 200 ? 'اتبعتت للأندرويد' : 'الأندرويد فشل'}، ووصلت لـ ${web} جهاز آيفون وويب`);
  }

  // ٢) تذكير الورد والاختبار المفاجئ. ما زاد عن ٣٠٠ يُرسل بعد ٥ دقائق
  const due = query({
    from: [{ collectionId: 'push_tokens' }], limit: 300,
    where: where('nextAt', 'LESS_THAN_OR_EQUAL', { timestampValue: new Date(now).toISOString() })
  });
  if (!due.length) return;
  const messages = JSON.parse(UrlFetchApp.fetch(SITE + 'assets/messages.json').getContentText());
  const plans = due.map(d => {
    const agenda = ((d.fields.agenda && d.fields.agenda.stringValue) || '').split(',').filter(Boolean).map(x => x.split(':'));
    const next = agenda.filter(x => +x[0] > now), last = agenda.filter(x => +x[0] <= now).pop();
    const list = last && now - last[0] <= LATE && messages[last[1]], m = Array.isArray(list) && list[(+last[2] || 0) % list.length];
    return { d, next, data: m && { title: m.title, body: m.quote ? `﴿${m.quote}﴾ [${m.ref}]\n${m.body}` : m.body, kind: last[1] } };
  });
  const codes = all(plans.map(({ d, next }) => update(d, {
    agenda: { stringValue: next.map(x => x.join(':')).join(',') },
    nextAt: next.length ? { timestampValue: new Date(+next[0][0]).toISOString() } : { nullValue: null }
  })));
  const sent = sendWeb(plans.filter((p, i) => codes[i] === 200 && p.data).map(p => [p.d, p.data]));
  console.log(`due: ${due.length}, sent: ${sent}`);
}

function token_(account) {
  const cache = CacheService.getScriptCache(), hit = cache.get('token');
  if (hit) return hit;
  const part = x => Utilities.base64EncodeWebSafe(x).replace(/=+$/, ''), t = Math.floor(Date.now() / 1000);
  const claim = part(JSON.stringify({ alg: 'RS256', typ: 'JWT' })) + '.' + part(JSON.stringify({
    iss: account.client_email, aud: 'https://oauth2.googleapis.com/token', iat: t, exp: t + 3600,
    scope: 'https://www.googleapis.com/auth/datastore https://www.googleapis.com/auth/firebase.messaging'
  }));
  const assertion = claim + '.' + part(Utilities.computeRsaSha256Signature(claim, account.private_key));
  const res = UrlFetchApp.fetch('https://oauth2.googleapis.com/token', {
    method: 'post', payload: { grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }, muteHttpExceptions: true
  });
  if (res.getResponseCode() !== 200) throw new Error('المفتاح مش مقبول من جوجل: ' + res.getResponseCode());
  const token = JSON.parse(res.getContentText()).access_token;
  cache.put('token', token, 3000);
  return token;
}
