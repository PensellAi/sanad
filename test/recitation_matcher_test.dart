import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/services/recitation_matcher.dart';

void main() {
  final kafirun = RecitationMatcher('قُلْ يَٰٓأَيُّهَا ٱلْكَٰفِرُونَ لَآ أَعْبُدُ مَا تَعْبُدُونَ'.split(' '));
  final nas = RecitationMatcher('قُلْ أَعُوذُ بِرَبِّ ٱلنَّاسِ مَلِكِ ٱلنَّاسِ إِلَٰهِ ٱلنَّاسِ مِن شَرِّ ٱلْوَسْوَاسِ ٱلْخَنَّاسِ'.split(' '));
  Heard hear(String s, {RecitationMatcher? m, int from = 0, bool resumed = false}) =>
      (m ?? kafirun).advance(RecitationMatcher.tokenize(s), from, resumed: resumed);

  test('النطق الصحيح يُقبل كله بدون شك', () {
    final h = hear('قل يا أيها الكافرون لا أعبد ما تعبدون');
    expect([h.words, h.used, h.unsure], [7, 8, <int>{}]);
  });
  test('الكلمة الخاطئة لا تُكشف', () => expect(hear('قل يا أيها المؤمنون').words, 2));
  test('كلمة أخطأ فيها المايك لا توقف الباقي، وتظهر غير مؤكدة', () {
    final h = hear('قل يا أيها المؤمنون لا أعبد ما');
    expect([h.words, h.unsure], [6, {2}]);
  });
  test('كلمة قصيرة لم تُسمع', () {
    final h = hear('قل أعوذ برب الناس ملك الناس إله الناس شر الوسواس الخناس', m: nas);
    expect([h.words, h.unsure], [12, {8}]);
  });
  test('حذف كلمة طويلة لا يُقبل إلا بعد انقطاع المايك', () {
    expect(hear('لا أعبد ما تعبدون', from: 2).words, 2);
    final h = hear('لا أعبد ما تعبدون', from: 2, resumed: true);
    expect([h.words, h.unsure], [7, {2}]);
  });
  test('حروف متقاربة الصوت', () => expect(hear('قل أعوز برب الناس', m: nas).words, 4));
  test('كلام عادي لا يكشف شيئاً', () => expect(hear('السلام عليكم ورحمة الله وبركاته', m: nas).words, 0));
  test('الاستعاذة والبسملة لا تُحتسب', () {
    int preface(String s, {bool basmalah = true}) =>
        RecitationMatcher.prefaceLength(RecitationMatcher.tokenize(s), basmalah: basmalah);
    expect(preface('بسم الله الرحمن الرحيم قل'), 4);
    expect(preface('أعوذ بالله من الشيطان الرجيم بسم الله الرحمن الرحيم قل'), 9);
    expect(preface('أعوذ بالله من الشيطان الرجيم سيقول', basmalah: false), 5);
    expect(preface('أعوذ برب الناس'), 0);
  });

  group('المايك يبدأ نصاً جديداً بعد السكوت في نفس الجلسة', () {
    final adiyat = 'وَإِنَّهُۥ لِحُبِّ ٱلْخَيْرِ لَشَدِيدٌ |۞ أَفَلَا يَعْلَمُ إِذَا بُعْثِرَ مَا فِى ٱلْقُبُورِ وَحُصِّلَ مَا فِى ٱلصُّدُورِ إِنَّ رَبَّهُم بِهِمْ يَوْمَئِذٍ لَّخَبِيرٌۢ'
        .replaceAll('|۞ ', '۞').split(' ');
    RecitationProgress start([List<String>? words]) =>
        RecitationProgress(words ?? adiyat, basmalah: false)..begin()..newSession();

    test('كل آية لوحدها، كما في سورة العاديات', () {
      final p = start();
      p.hear(['وإنه لحب الخير']);
      p.hear(['وإنه لحب الخير لشديد']);
      expect(p.revealed, 4);
      p.hear(['أفلا']);
      p.hear(['افلا يعلم اذا بعثر ما في القبور']);
      expect([p.revealed, p.pending, p.unsure], [11, '', <int>{}]);
      p.hear(['وحصل ما في الصدور']);
      expect([p.revealed, p.pending], [15, '']);
      p.hear(['ان ربهم بهم يومئذ لخبير']);
      expect([p.done, p.unsure], [true, <int>{}]);
    });
    test('النتيجة النهائية ترجع بكل ما قيل', () {
      final p = start();
      p.hear(['وإنه لحب الخير لشديد']);
      p.hear(['أفلا يعلم إذا']);
      expect(p.revealed, 7);
      p.hear(['وإنه لحب الخير لشديد أفلا يعلم إذا بعثر ما في القبور']);
      expect([p.revealed, p.pending], [11, '']);
    });
    test('آية متكررة لا تُحتسب إلا لو قيلت مرتين', () {
      final p = start('فَإِنَّ مَعَ ٱلْعُسْرِ يُسْرًا إِنَّ مَعَ ٱلْعُسْرِ يُسْرًا'.split(' '));
      for (final t in ['فإن', 'فإن مع', 'فإن مع العسر', 'فإن مع العسر يسرا', 'فإن مع العسر يسرا']) {
        p.hear([t]);
      }
      expect(p.revealed, 4);
      p.hear(['إن']);
      p.hear(['إن مع العسر يسرا']);
      expect(p.done, true);
    });
    test('تصحيح المايك لكلمة لا يكرر الاحتساب', () {
      final p = start('لَآ أَعْبُدُ مَا تَعْبُدُونَ وَلَآ أَنتُمْ عَٰبِدُونَ مَآ أَعْبُدُ'.split(' '));
      for (final t in ['لا', 'لا أعبد', 'لأعبد ما', 'لا أعبد ما تعبدون', 'لا أعبد ما تعبدون', 'لا أعبد ما تعبدون ولا']) {
        p.hear([t]);
      }
      expect(p.revealed, 5);
    });
    test('كلام غريب بعد السكوت لا يكشف شيئاً', () {
      final p = start();
      p.hear(['وإنه لحب الخير لشديد']);
      p.hear(['تعال نتغدى يا محمد']);
      expect([p.revealed, p.pending], [4, 'تعال نتغدى يا محمد']);
      p.hear(['أفلا يعلم إذا بعثر']);
      expect(p.revealed, 8);
    });
    test('التلميح والمايك شغال: يكمّل في نفس الجملة، سواء قال الكلمة أو لا', () {
      for (final said in ['وإنه لحب الخير أفلا يعلم إذا', 'وإنه لحب الخير لشديد أفلا يعلم إذا']) {
        final p = start();
        p.hear(['وإنه لحب الخير']);
        p.hint();
        p.hear(['وإنه لحب الخير']); // تحديث متأخر بنفس الكلام
        expect(p.revealed, 4);
        p.hint();
        expect(p.revealed, 5);
        p.hear(['$said بعثر']);
        expect(p.revealed, 8);
      }
    });
    test('التلميح ثم نص جديد', () {
      final p = start();
      p.hear(['وإنه لحب الخير']);
      p.hint();
      expect(p.revealed, 4);
      p.hear(['أفلا يعلم إذا']);
      expect(p.revealed, 7);
    });
  });
}
