import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/wird_plan.dart';
import '../models/wird_split.dart';
import '../models/wird_source.dart';

class SurahMeta {
  final int number;
  final String name;
  final int numberOfAyahs;
  const SurahMeta({required this.number, required this.name, required this.numberOfAyahs});
}

class QuranApiService {
  QuranApiService._();
  static final QuranApiService instance = QuranApiService._();

  static const List<int> shortSurahOrder = [
    112, 113, 114, 111, 110, 109, 108, 107, 106, 105,
    104, 103, 102, 101, 100, 99, 98, 97, 96, 95,
    94, 93, 92, 91, 90, 89, 88, 87, 86, 85,
    84, 83, 82, 81, 80, 79, 78,
  ];

  /// نص المصحف يُعرض كما ورد من المصدر: لا حذف لأي رمز.
  /// التحويل الوحيد: المصدر يرمّز التنوين المتتابع بميم صغيرة ترسمها الخطوط العادية كعلامة إقلاب،
  /// فنستخدم رموز Unicode المخصصة له. الإقلاب الحقيقي (قبل الباء) له ترميز مختلف ولا يتأثر.
  String _clean(String s) => s
      .replaceAll('\uFEFF', '')
      .replaceAll('\u064B\u06ED', '\u08F0')
      .replaceAll('\u064C\u06ED', '\u08F1')
      .replaceAll('\u064D\u06E2', '\u08F2')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static final _letter = RegExp(r'[\u0621-\u063A\u0641-\u064A\u0671]');

  /// علامات الوقف ورموز الأحزاب المنفصلة بمسافة ليست كلمات: تُلصق بالكلمة المجاورة بدل حذفها.
  List<String> _splitWords(String text) {
    final out = <String>[];
    var lead = '';
    for (final t in _clean(text).split(' ').where((w) => w.isNotEmpty)) {
      if (_letter.hasMatch(t)) {
        out.add('$lead$t');
        lead = '';
      } else if (out.isNotEmpty) {
        out.last = '${out.last} $t';
      } else {
        lead += '$t ';
      }
    }
    return out;
  }

  String _stripLeadingBasmalah(String text, int surahNum, int ayahInSurah) {
    if (surahNum == 1 || surahNum == 9 || ayahInSurah != 1) return text;
    final patterns = [
      RegExp(r'^بِسْمِ\s+ٱللَّهِ\s+ٱلرَّحْمَـٰنِ\s+ٱلرَّحِيمِ\s*'),
      RegExp(r'^بِسْمِ\s+اللَّهِ\s+الرَّحْمَنِ\s+الرَّحِيمِ\s*'),
      RegExp(r'^بسم\s+الله\s+الرحمن\s+الرحيم\s*'),
    ];
    for (final p in patterns) {
      if (p.hasMatch(text)) return text.replaceFirst(p, '').trim();
    }
    final words = text.split(RegExp(r'\s+'));
    if (words.length >= 5) {
      final normFirst = words.take(4).join(' ')
          .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'), '')
          .replaceAll('ٱ', 'ا');
      if (normFirst.contains('بسم الله الرحمن الرحيم')) {
        return words.skip(4).join(' ').trim();
      }
    }
    return text;
  }

  static String arDigits(int n) {
    const ar = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return n.toString().split('').map((c) {
      final code = c.codeUnitAt(0) - 48;
      return (code >= 0 && code <= 9) ? ar[code] : c;
    }).join();
  }

  /// كل ورد من سورة واحدة وصفحة واحدة، وآياته كاملة (wird_split.dart).
  /// مدى اختاره المستخدم من نص ورد: يبدأ من مكانه وينتهي مع الورد.
  List<DailyWird> _wirds(List<dynamic> ayahs) {
    final slices = <List<Map<String, dynamic>>>[];
    for (final a in ayahs.cast<Map<String, dynamic>>()) {
      final number = a['number'] as int;
      if (slices.isEmpty || (testStart?.call(number) ?? wirdStarts.contains(number))) slices.add([]);
      slices.last.add(a);
    }
    return [for (final s in slices) _wird(s)];
  }

  DailyWird _wird(List<Map<String, dynamic>> ayahs) {
    final first = ayahs.first, surah = first['surah']['number'] as int;
    return DailyWird(
      surahTitle: _clean(first['surah']['name'] as String),
      surahNumber: surah,
      pageNumber: first['page'] as int,
      juzNumber: first['juz'] as int,
      showBasmalah: first['numberInSurah'] == 1 && surah != 1 && surah != 9,
      globalAyahNumbers: [for (final a in ayahs) a['number'] as int],
      tokens: [
        for (final a in ayahs) ...[
          for (final w in wordsOf(a)) AyahToken.word(w),
          AyahToken.ayah(arDigits(a['numberInSurah'] as int)),
        ],
      ],
    );
  }

  Future<List<SurahMeta>> fetchAllSurahs() async {
    final surahs = (await _quran)['surahs'] as List<dynamic>;
    return [
      for (final (i, s) in surahs.indexed)
        SurahMeta(number: i + 1, name: _clean(_surahName(s)), numberOfAyahs: (s['ayahs'] as List<dynamic>).length),
    ];
  }

  // نص المصحف كله داخل التطبيق: لا يعتمد على خدمة خارجية ويعمل بدون إنترنت.
  // rootBundle.load وليس loadString: الأخيرة تفتح isolate للملفات الكبيرة.
  late final Future<Map<String, dynamic>> _quran = rootBundle
      .load('assets/quran/quran-v1.json')
      .then((data) => jsonDecode(utf8.decode(Uint8List.sublistView(data))) as Map<String, dynamic>);

  /// سكون المصحف غير موجودة في خط الواجهة، فتظهر مربعاً في اسم السورة.
  static String _surahName(dynamic surah) => (surah['name'] as String).replaceAll('\u06E1', '\u0652');

  /// كل آيات المصحف بالترتيب، ومع كل آية سورتها وجزؤها وصفحتها.
  late final Future<List<Map<String, dynamic>>> _ayahs = _quran.then((q) {
    final juzStarts = q['juz'] as List<dynamic>, pageStarts = q['page'] as List<dynamic>;
    final out = <Map<String, dynamic>>[];
    var juz = 0, page = 0;
    for (final (i, surah) in (q['surahs'] as List<dynamic>).indexed) {
      for (final (k, text) in (surah['ayahs'] as List<dynamic>).indexed) {
        final number = out.length + 1;
        if (juz < juzStarts.length && juzStarts[juz] == number) juz++;
        if (page < pageStarts.length && pageStarts[page] == number) page++;
        out.add({
          'number': number, 'numberInSurah': k + 1, 'text': text, 'juz': juz, 'page': page,
          'surah': {'number': i + 1, 'name': _surahName(surah)},
        });
      }
    }
    return out;
  });

  Future<List<Map<String, dynamic>>> allAyahs() => _ayahs;
  String cleanName(String name) => _clean(name);

  /// كلمات آية من [allAyahs] كما تظهر في الورد.
  List<String> wordsOf(Map<String, dynamic> ayah) => _splitWords(
      _stripLeadingBasmalah(ayah['text'] as String, ayah['surah']['number'] as int, ayah['numberInSurah'] as int));

  /// بيانات سورة ('surah') أو جزء ('juz').
  Future<Map<String, dynamic>> _fetchRaw(String kind, int number) async {
    final fake = testSource;
    if (fake != null) return fake(kind, number);
    final ayahs = await _ayahs;
    if (kind == 'juz') return {'number': number, 'ayahs': [for (final a in ayahs) if (a['juz'] == number) a]};
    final own = [for (final a in ayahs) if (a['surah']['number'] == number) a];
    return {'number': number, 'name': own.first['surah']['name'], 'ayahs': own};
  }

  @visibleForTesting
  static Future<Map<String, dynamic>> Function(String kind, int number)? testSource;
  @visibleForTesting
  static bool Function(int ayah)? testStart;

  /// نسخ النص التي كانت تُحفظ على الجهاز مع كل سورة: لم تعد مستخدمة.
  static Future<void> deleteOldCache(SharedPreferences prefs) async {
    for (final key in prefs.getKeys().where((k) => k.startsWith('sanad_raw_') || k.startsWith('sanad_surah_list_')).toList()) {
      await prefs.remove(key);
    }
  }

  Future<List<DailyWird>> fetchSurahChunks(int surahNumber) async =>
      _wirds((await _fetchRaw('surah', surahNumber))['ayahs'] as List<dynamic>);

  Future<List<DailyWird>> fetchJuzChunks(int juzNumber) async =>
      _wirds((await _fetchRaw('juz', juzNumber))['ayahs'] as List<dynamic>);

  /// أوراد جزء من سورة أو من جزء، بنفس التقسيم.
  Future<List<DailyWird>> fetchRange(AyahRange range) async {
    final data = range.surah != null ? await _fetchRaw('surah', range.surah!) : await _fetchRaw('juz', range.juz!);
    final all = data['ayahs'] as List<dynamic>;
    return _wirds(all.sublist((range.from - 1).clamp(0, all.length - 1), range.to.clamp(1, all.length)));
  }

  /// «البقرة · آية ١٤٢» لكل آية في الجزء بالترتيب.
  Future<List<String>> juzAyahLabels(int juz) async => [
        for (final a in (await _fetchRaw('juz', juz))['ayahs'] as List<dynamic>)
          '${_clean(a['surah']['name'] as String)} · آية ${arDigits(a['numberInSurah'] as int)}',
      ];
}
