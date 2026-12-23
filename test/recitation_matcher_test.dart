import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/services/recitation_matcher.dart';

void main() {
  final words = 'قُلْ يَٰٓأَيُّهَا ٱلْكَٰفِرُونَ لَآ أَعْبُدُ مَا تَعْبُدُونَ'.split(' ');
  int hear(String s) => RecitationMatcher(words).advance(RecitationMatcher.tokenize(s), 0);

  test('النطق الصحيح للألف الخنجرية يُقبل', () => expect(hear('قل يا أيها الكافرون لا أعبد ما تعبدون'), 7));
  test('الكلمة الخاطئة لا تُكشف', () => expect(hear('قل يا أيها المؤمنون'), 2));
  test('البسملة لا تُحتسب', () {
    expect(RecitationMatcher.skipBasmalah(['بسم', 'الله', 'الرحمن', 'الرحيم', 'قل']), ['قل']);
  });
}
