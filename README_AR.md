# تطبيق سند (Sanad) — مشروع Flutter الحقيقي

هذا المشروع يحتوي على الهيكل الأساسي الجاهز لتشغيل **تطبيق سند** على موبايلك مع **ودجت الشاشة الرئيسية الحقيقي** وتسميع الأربع سطور الفارغة وإعدادات نقطة البداية (السور الصغيرة / جزء معين / سورة معينة).

## 1. الفرق بين GitHub و Cloud Firestore
- **GitHub:** لرفع الكود ومشاركته وبناء ملف **APK تلقائياً عبر GitHub Actions** لتنزيله على موبايلك بدون تعقيد.
- **Cloud Firestore:** لتخزين **تقدم المستخدم والإعدادات** (هو بدأ من أنهي جزء أو سورة ووصل لأربع سطور رقم كام) مع عمل التطبيق أوفلاين عبر `SharedPreferences`.

## 2. تشغيله على موبايلك في 4 خطوات
1. أنشئ مشروع Flutter جديد:
   `flutter create --org com.sanad.app --project-name sanad sanad`
2. انسخ الملفات الموجودة داخل هذا المجلد (`pubspec.yaml` و`lib/` و`android/...`) مكان الملفات الافتراضية.
3. نزّل الحزم وشغّل على موبايلك:
   `flutter pub get`
   `flutter run`
4. لاستخراج ملف **APK** للتثبيت المباشر:
   `flutter build apk --release`

## 3. تفعيل الودجت في AndroidManifest.xml
أضف داخل وسم `<application>` في `android/app/src/main/AndroidManifest.xml`:
```xml
<receiver
    android:name="com.sanad.app.sanad.SanadWidgetProvider"
    android:exported="false">
    <intent-filter>
        <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
    </intent-filter>
    <meta-data
        android:name="android.appwidget.provider"
        android:resource="@xml/sanad_widget_info" />
</receiver>
```
وأضف صلاحية المايكروفون والإنترنت فوق `<application>`:
```xml
<uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.INTERNET" />
<queries>
    <intent>
        <action android:name="android.speech.RecognitionService" />
    </intent>
</queries>
```

## 4. تفعيل Cloud Firestore
1. أنشئ مشروعاً مجانياً على Firebase Console وأضف تطبيق Android باسم الحزمة `com.sanad.app.sanad`.
2. نزّل ملف `google-services.json` وضعه داخل `android/app/`.
3. فعّل **Cloud Firestore** في وضع **Production**. لا تستخدم الوضع التجريبي: يسمح لأي شخص بقراءة وتعديل بيانات كل المستخدمين.
4. انشر قواعد الحماية الموجودة في `firestore.rules`:
   `npx firebase-tools deploy --only firestore:rules --project sanadquran-c88e9`
   أو انسخ محتوى الملف في **Firestore ← Rules** واضغط **Publish**.

## 5. بناء ملف APK تلقائياً عبر GitHub Actions (بدون Android Studio)
1. ارفع محتويات هذا المجلد (بما فيها مجلد `.github/workflows/build_apk.yml`) إلى مستودع جديد على **GitHub**.
2. افتح تبويب **Actions** في المستودع.
3. ستجد عملية **Build Sanad Android APK** تعمل تلقائياً (أو اضغط **Run workflow**).
4. بعد انتهاء البناء، نزّل الملف من قسم **Artifacts** وثبّته على موبايلك.

بدون مفتاح توقيع اسم الملف يكون **sanad-test-apk** وهو للتجربة فقط، ولازم تمسح النسخة القديمة قبل تثبيت الجديدة. للنشر أنشئ مفتاحاً ثابتاً مرة واحدة واحتفظ بنسخة منه في مكان آمن:
`keytool -genkeypair -v -keystore sanad.jks -alias sanad -keyalg RSA -keysize 2048 -validity 10000`
ثم أضف في **Settings ← Secrets and variables ← Actions**:
- `ANDROID_KEYSTORE_BASE64`: ناتج `base64 -w0 sanad.jks`
- `ANDROID_KEYSTORE_PASSWORD`: كلمة سر المفتاح

بعدها يصبح اسم الملف **sanad-release-apk**. لا ترفع ملف `sanad.jks` على GitHub أبداً.

## 6. التجربة الفورية على الآيفون بدون حساب مطور Apple (PWA عبر GitHub Pages)
1. ارفع محتويات هذا المجلد (بما فيها `index.html` و`.github/workflows/deploy_pwa.yml`) إلى مستودع **GitHub**.
2. افتح **Settings ← Pages** في المستودع واختر **Source: GitHub Actions**.
3. من تبويب **Actions** شغّل **Deploy Sanad PWA to GitHub Pages** — هيديك رابط دائم مجاني باسمك.
4. افتح الرابط في **Safari** على الآيفون واضغط **Share ← Add to Home Screen** (إضافة إلى الشاشة الرئيسية).

## 7. ودجت الآيفون الأصلي (WidgetKit)
- ملف الودجت جاهز داخل `ios/SanadWidget/SanadWidget.swift`.
- المايك: أضف في `ios/Runner/Info.plist` المفتاحين `NSMicrophoneUsageDescription` و`NSSpeechRecognitionUsageDescription` (يضيفهما GitHub Actions تلقائياً).
- لتفعيله: افتح المشروع في **Xcode** (على Mac)، وأضف **Widget Extension** باسم `SanadWidget` وفعّل **App Group** باسم `group.com.sanad.app` لكل من التطبيق والودجت.
- يمكنك تجربته على آيفونك **مجاناً بحساب Apple ID العادي** (صلاحية ٧ أيام قابلة للتجديد)، ولا تحتاج حساب Apple Developer المدفوع إلا عند النشر على **TestFlight** أو **App Store**.

## النقاط وأشكال الودجت والترتيب
- فتح التطبيق +1 يومياً، تسميع ورد +1، صديق يسجّل بحساب موثّق من رابط الدعوة +10.
- كل 100 نقطة من **إجمالي** النقاط تفتح شكل ودجت جديد ويتطبّق تلقائياً: الزمرد الليلي، الذهب الأندلسي، الفيروز، الليل الملكي. قائمة الأشكال في `lib/models/widget_theme.dart` و `index.html` و `SanadWidgetProvider.kt` و `SanadWidget.swift` ولازم تفضل متطابقة.
- الترتيب شهري: أعلى 20، ولو المستخدم خارجهم يظهر ترتيبه في الآخر. متاح في الويب وتطبيق الأندرويد بعد تسجيل الدخول.

## الحساب والمزامنة في تطبيق الأندرويد
- نفس حساب الموقع ونفس مستند `users/{uid}`. التحويل في `lib/models/cloud_progress.dart`، والعمليات في `lib/services/cloud_service.dart`.
- دخول جوجل يحتاج تسجيل بصمة SHA-1 لمفتاح التوقيع في Firebase ← Project settings ← تطبيق الأندرويد. البصمة تظهر في ملخص تشغيل Build Sanad Android APK.

## نشر نسخة الأندرويد
شغّل `tools/setup_signing.ps1` مرة واحدة على ويندوز لإنشاء مفتاح التوقيع وإضافته كـ GitHub secrets (المفتاح يُحفظ خارج المشروع). بعدها، كل push على main ينشر Release جديد، وزر الأندرويد في `landing.html` يحمّل آخر إصدار تلقائياً.

## الصوت والمايك
- صوت الودجت خدمة أمامية (`WidgetAudioService.kt`)، لأن أندرويد يجمّد التطبيق المغلق بعد أول آية. تركيز الصوت يمنع عمله مع صوت التطبيق.
- `lib/services/recitation_listener.dart` يعيد فتح المايك بعد كل جلسة حتى يوقفه المستخدم. المقابل في الويب: `openRecognition` في `index.html`.
- الكلمة التي لم يسمعها المايك بوضوح، وما بعدها صحيح، تنكشف بلون ذهبي ليراجعها المستخدم.

## الضغط العالي والتشغيل بدون إنترنت
المراقبة والنسخ الاحتياطي والفاتورة وتفاصيل العمل بدون إنترنت في `docs/OPERATIONS_AR.md`.

بعد أي تعديل في تنسيق `index.html` أو `landing.html`، النشر يبني `styles.css` تلقائياً. لمعاينته على جهازك شغّل الأمر الموجود في `tools/tailwind.config.js`.

## المتاجر
- كل بناء على `main` يضيف للإصدار ملفين بنفس المفتاح: `sanad.apk` للتحميل المباشر و`sanad.aab` لـ Google Play.
- سياسة الخصوصية وخطوات حذف الحساب: `privacy.html` (رابط الحذف: `privacy.html#delete`).
- حذف الحساب: `deleteAccount` في `cloud_service.dart` ومقابله في `index.html`، ويحتاج نشر `firestore.rules`.
