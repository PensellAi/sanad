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
}
