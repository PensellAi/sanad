// نسخة جديدة من الاسم تحذف كل ما خُزّن قبلها (v3 كانت تخزّن حتى ملفات الصوت بلا حد).
const CACHE_NAME = 'sanad-pwa-v4';
const AUDIO_CACHE = 'sanad-audio-v1'; // تلاوة نزّلها المستخدم: لا تُحذف مع التحديث
const MUSHAF_CACHE = 'sanad-mushaf-v1'; // خطوط صفحات المصحف: ثابتة، ولا تنزل من جديد مع التحديث
// ملفات رقم إصدارها في اسمها: لا تتغير، فنأخذها من الجهاز مباشرة.
const FIXED = /\/assets\/(quran|mushaf)\/|^https:\/\/www\.gstatic\.com\/firebasejs\/|^https:\/\/fonts\.gstatic\.com\//;
const FONT_LIST = 'https://fonts.googleapis.com/';

self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(keys.filter((k) => k !== CACHE_NAME && k !== AUDIO_CACHE && k !== MUSHAF_CACHE).map((k) => caches.delete(k)))
    ).then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const { request } = event, { url } = request;
  if (request.method !== 'GET' || url.includes('/version.json')) return;
  const fixed = FIXED.test(url);
  // الصوت وقاعدة البيانات وأي موقع آخر: مباشرة بدون تخزين
  if (!fixed && !url.startsWith(self.location.origin) && !url.startsWith(FONT_LIST)) return;

  const saved = () => caches.match(request, { ignoreSearch: request.mode === 'navigate' });
  const online = () => fetch(request).then((res) => {
    if (res.ok && res.status === 200) {
      const copy = res.clone();
      caches.open(url.includes('/assets/mushaf/') ? MUSHAF_CACHE : CACHE_NAME).then((c) => c.put(request, copy)).catch(() => {});
    }
    return res;
  });

  event.respondWith(fixed ? saved().then((hit) => hit || online()) : networkFirst(online, saved));
});

// إشعار من tools/send_notifications.mjs. الآيفون يلغي الإذن لو وصلت رسالة ولم نعرضها.
self.addEventListener('push', (event) => {
  let sent = {};
  try { sent = event.data.json(); } catch (e) {}
  const m = { ...sent.notification, ...sent.data };
  event.waitUntil(self.registration.showNotification(m.title || 'سند', {
    body: m.body || 'وردك مستنيك', icon: 'icon-192.png', lang: 'ar', dir: 'rtl', tag: m.kind || 'news', data: { kind: m.kind }
  }));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const quiz = (event.notification.data || {}).kind === 'quiz';
  event.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((pages) => {
    const page = pages.find((p) => p.url.split('?')[0] === self.registration.scope || p.url.includes('/index.html'));
    if (!page) return self.clients.openWindow(self.registration.scope + (quiz ? '?quiz=1' : ''));
    if (quiz) page.postMessage({ open: 'quiz' });
    return page.focus();
  }));
});

// الشبكة أولاً. لو أخطأت أو تأخرت ٦ ثوانٍ، نعرض المحفوظ إن وُجد.
async function networkFirst(online, saved) {
  const network = online();
  const late = new Promise((done) => setTimeout(done, 6000));
  const first = await Promise.race([network, late]).catch(() => null);
  if (first && first.status < 500) return first;
  return (await saved()) || network;
}
