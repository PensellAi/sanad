# تشغيل سند ومراقبته

## المراقبة
- **صفحة الحالة:** https://pensellai.github.io/sanad/health.html تفحص الموقع ونص القرآن والصوت وقاعدة البيانات وتسجيل الدخول.
- **فحص تلقائي كل ساعة:** `.github/workflows/health.yml`. لو خدمة وقفت، التشغيل يفشل و GitHub يبعت إيميل لصاحب المستودع (لو إشعارات Actions مفعّلة في حسابه). GitHub يوقف الفحص المجدول لو المستودع ماحصلش فيه أي commit لمدة ٦٠ يوم، ويرجع بزرار Enable workflow.
- **أعطال المستخدمين (Sentry):** الكود جاهز ومقفول. لتشغيله، اعمل مشروعين في sentry.io (Browser و Flutter) وحط الـ DSN في `SENTRY_DSN` في `index.html` وفي `sentryDsn` في `lib/services/error_reporter.dart`، وأضف Sentry لقائمة الخدمات في `privacy.html`. الـ DSN مش سر. كل جهاز يبعت ١٠ أعطال بالكتير في الجلسة، وبدون إيميل أو IP منّا.

## النسخ الاحتياطي لقاعدة البيانات
غير مفعّل. محتاج خطة Blaze في Firebase (دفع حسب الاستخدام). بعد التحويل، من Cloud Shell في console.cloud.google.com (مشروع sanadquran-c88e9):

```bash
gcloud firestore backups schedules create --project=sanadquran-c88e9 --database='(default)' --recurrence=daily --retention=7d
```

تجربة الاستعادة (في قاعدة جديدة، فالأصلية لا تتأثر):

```bash
gcloud firestore backups list --project=sanadquran-c88e9
```

```bash
gcloud firestore databases restore --project=sanadquran-c88e9 --source-backup=اسم_النسخة --destination-database=restore-test
```

افتح `restore-test` من صفحة Firestore وقارن عدد المستندات في `users`، وبعدها امسحها حتى لا تُحسب عليك:

```bash
gcloud firestore databases delete --project=sanadquran-c88e9 --database=restore-test
```

## الفهارس (Indexes)
Firestore يفهرس كل حقل تلقائياً. `firestore.indexes.json` يلغي فهرسة التواريخ والحقول التي لا نبحث بها: فهرس قيم متتالية مثل الوقت يحدّ الكتابة بحوالي ٥٠٠ في الثانية. لتطبيقه:

```bash
npx firebase-tools deploy --only firestore:indexes --project sanadquran-c88e9
```

## الفاتورة
- خطة Spark المجانية لا تصدر فاتورة: عند ٥٠ ألف قراءة أو ٢٠ ألف كتابة في اليوم تتوقف المزامنة والترتيب لحد اليوم التالي، والحفظ والتسميع يكملان على الجهاز.
- لو حوّلت إلى Blaze: Google Cloud ← Billing ← Budgets & alerts ← Create budget. هذا **تنبيه** وليس حداً يوقف الصرف.

## اختبار التحميل
`tools/load_test.mjs` يعمل على المحاكي المحلي فقط. آخر نتيجة لألف مستخدم دخلوا في ٥ ثوانٍ: نجحوا كلهم، ٢٦ قراءة و٥ كتابات للمستخدم. الزمن على المحاكي لا يمثل سرعة Firebase الحقيقية.

## بدون إنترنت
- النص والتسميع والحفظ على الجهاز. الصوت: أوراد اليوم وما بعدها تنزل تلقائياً، وأي جزء من الإعدادات (`audio_store.dart` ومقابله `saveAudio` في `index.html`).
- الأندرويد يحفظ من `cdn.islamic.network` بجودة ٦٤. الموقع يحفظ من `verses.quran.com` لأن الأول لا يسمح للمتصفح بالحفظ (CORS).
- المايك بدون نت يعتمد على وجود التعرف الصوتي العربي على الموبايل. لو غير موجود، تظهر رسالة أن الجهاز غير متصل، والمستخدم يتنقل بين الأوراد ويسمّع لما النت يرجع.
- عند رجوع النت: محفوظ الجهاز والحساب يُجمعان (`mergeOffline`)، والنقاط المنتظرة تُرسل دفعة (حتى ١٠) كل ٣١ ثانية لأن `firestore.rules` لا تقبل أسرع. الحد ٥٠ ورد و٣ اختبارات مفاجئة في اليوم، والزيادة تنتظر على الجهاز لليوم التالي ولا تُحذف.

## الإشعارات والاختبار المفاجئ
- **النصوص** كلها في `assets/messages.json` (التطبيق والموقع والسيرفر). الآيات منسوخة من ملف المصحف، و `flutter test` يقارنها به كلمة كلمة.
- **المواعيد** في `planReminders`: نسخة في `lib/services/reminders.dart` ونسخة في `index.html`، ولازم يفضلوا متطابقين.
- **الاختبار يفتح وحده:** `quizDue` (نفس الملفين) تقرر هل فات ميعاد اختبار لم يظهر. النقاط: ٣ من غير تلميح، ١ بتلميح واحد، والرابع في اليوم من غير نقاط (يوم السيرفر UTC).
- **الأندرويد:** التذكير والاختبار يشتغلوا من الموبايل نفسه (`Reminders.kt`) وبدون نت. بعض الموبايلات (شاومي وأوبو وهواوي) توقف التطبيقات في الخلفية لتوفير البطارية، والحل من إعدادات البطارية: سند ← بدون قيود.
- **الآيفون والويب:** الجهاز يكتب مواعيده في `push_tokens`، و `.github/workflows/notifications.yml` يشغّل `tools/send_notifications.mjs` كل ربع ساعة ويرسل ما حان وقته. GitHub ممكن يتأخر، وما فات عليه ٣ ساعات لا يُرسل. الآيفون يحتاج iOS 16.4 أو أحدث وسند مضاف للشاشة الرئيسية.
- **رسالة لكل المسجّلين:** بطاقة في الإعدادات تظهر لحساب `sanadquranapp@gmail.com` فقط. لتغيير الحساب: `firestore.rules` و `CloudService.ownerEmail` و `OWNER_EMAIL` في `index.html`.
- **المطلوب مرة واحدة:** نشر `firestore.rules`، ثم Firebase ← Project settings ← Service accounts ← Generate new private key، ونسخ محتوى الملف كله في GitHub ← Settings ← Secrets and variables ← Actions باسم `FIREBASE_SERVICE_ACCOUNT`. الملف ده سر: يتمسح من الجهاز بعد النسخ ولا يُرفع في المشروع. من غيره الإرسال يتخطى نفسه بدون خطأ.
- GitHub يوقف الإرسال المجدول لو مفيش أي commit لمدة ٦٠ يوم، ويرجع بزرار Enable workflow.

## المستخدمين وبلاغات الأسماء
- بطاقة في الإعدادات تظهر لحساب `sanadquranapp@gmail.com` فقط: عدد المسجّلين وقائمتهم (`users`)، والبلاغات (`name_reports`). الزوار من غير حساب مش محسوبين. فتح القائمة يكلّف قراءة عن كل مستخدم.
- «أخفي الاسم» يكتب الحساب والاسم في `moderation/names`، وكل الأجهزة تعرض «حافظ للقرآن» مكانه. لو صاحبه كتب اسماً تانياً يظهر الجديد. محتاج نشر `firestore.rules`.

## مصدر النص
Tanzil (برواية حفص، الرسم العثماني)، رخصة CC BY 3.0 — https://tanzil.net
