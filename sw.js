// نسخة جديدة من الاسم تحذف كل ما خُزّن قبلها (v3 كانت تخزّن حتى ملفات الصوت بلا حد).
const CACHE_NAME = 'sanad-pwa-v4';
const AUDIO_CACHE = 'sanad-audio-v1'; // تلاوة نزّلها المستخدم: لا تُحذف مع التحديث
// ملفات رقم إصدارها في اسمها: لا تتغير، فنأخذها من الجهاز مباشرة.
const FIXED = /\/assets\/quran\/|^https:\/\/www\.gstatic\.com\/firebasejs\/|^https:\/\/fonts\.gstatic\.com\//;
const FONT_LIST = 'https://fonts.googleapis.com/';

self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(keys.filter((k) => k !== CACHE_NAME && k !== AUDIO_CACHE).map((k) => caches.delete(k)))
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
      caches.open(CACHE_NAME).then((c) => c.put(request, copy)).catch(() => {});
    }
    return res;
  });

  event.respondWith(fixed ? saved().then((hit) => hit || online()) : networkFirst(online, saved));
});

// الشبكة أولاً. لو أخطأت أو تأخرت ٦ ثوانٍ، نعرض المحفوظ إن وُجد.
async function networkFirst(online, saved) {
  const network = online();
  const late = new Promise((done) => setTimeout(done, 6000));
  const first = await Promise.race([network, late]).catch(() => null);
  if (first && first.status < 500) return first;
  return (await saved()) || network;
}
