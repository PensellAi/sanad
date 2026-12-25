import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/wird_plan.dart';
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

  String _toArDigits(int n) {
    const ar = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return n.toString().split('').map((c) {
      final code = c.codeUnitAt(0) - 48;
      return (code >= 0 && code <= 9) ? ar[code] : c;
    }).join();
  }

  /// تقسيم ذكي ومتوازن لقسم «ورد اليوم»:
  /// 1) كل ورد يخص سورة واحدة فقط (لا يجمع سورتين أبداً).
  /// 2) لا يقطع أي آية في المنتصف (ينتهي دائماً عند رقم آية كامل).
  /// 3) السور القصيرة (≤ 36 كلمة) تُعرض كاملة في ورد واحد.
  /// 4) السور الأكبر تُقسّم بالتساوي (نص ونص / ثلث وثلث...) بدون ترك سطر وحيد في الآخر.
  List<DailyWird> _sliceSingleSurahBalanced(
    List<Map<String, dynamic>> ayahs,
    String fallbackTitle,
    int fallbackSurahNumber,
    int fallbackJuz,
  ) {
    if (ayahs.isEmpty) return const [];

    final prepared = <Map<String, dynamic>>[];
    int totalWords = 0;

    for (final a in ayahs) {
      final sMap = a['surah'] as Map<String, dynamic>?;
      final sNum = sMap != null ? (sMap['number'] as int) : fallbackSurahNumber;
      final sTitle = sMap != null ? _clean(sMap['name'] as String) : fallbackTitle;
      final aInSurah = (a['numberInSurah'] as int?) ?? 1;
      final words = _splitWords(_stripLeadingBasmalah((a['text'] as String?) ?? '', sNum, aInSurah));
      totalWords += words.length;
      prepared.add({
        'words': words,
        'ayahInSurah': aInSurah,
        'globalNum': (a['number'] as int?) ?? 1,
        'page': (a['page'] as int?) ?? 1,
        'juz': (a['juz'] as int?) ?? fallbackJuz,
        'surahNum': sNum,
        'surahTitle': sTitle,
      });
    }

    DailyWird buildChunk(List<Map<String, dynamic>> slice) {
      final first = slice.first;
      final sNum = first['surahNum'] as int;
      final showBasmalah = (first['ayahInSurah'] as int) == 1 && sNum != 1 && sNum != 9;
      final tokens = <AyahToken>[];
      final globals = <int>[];

      for (final p in slice) {
        globals.add(p['globalNum'] as int);
        for (final w in (p['words'] as List<String>)) {
          tokens.add(AyahToken.word(w));
        }
        tokens.add(AyahToken.ayah(_toArDigits(p['ayahInSurah'] as int)));
      }

      return DailyWird(
        surahTitle: first['surahTitle'] as String,
        surahNumber: sNum,
        pageNumber: first['page'] as int,
        juzNumber: first['juz'] as int,
        showBasmalah: showBasmalah,
        globalAyahNumbers: globals,
        tokens: tokens,
      );
    }

    // 1) لو السورة قصيرة (حتى ~36 كلمة): تبقى كاملة في ورد واحد
    if (totalWords <= 36 || prepared.length == 1) {
      return [buildChunk(prepared)];
    }

    // 2) احسب عدد الأوراد المتوازن (حوالي ~20 كلمة للورد بدون بقايا سطر يتيم)
    int numChunks = (totalWords / 20.0).round();
    if (numChunks < 2) numChunks = 2;
    if (numChunks > prepared.length) numChunks = prepared.length;

    final chunks = <DailyWird>[];
    int startIdx = 0;
    int consumedWords = 0;

    for (int c = 0; c < numChunks; c++) {
      final remainingChunks = numChunks - c;
      if (remainingChunks == 1) {
        chunks.add(buildChunk(prepared.sublist(startIdx)));
        break;
      }

      final remainingWords = totalWords - consumedWords;
      final idealChunkWords = remainingWords / remainingChunks;
      final maxEnd = prepared.length - (remainingChunks - 1);

      int bestEnd = startIdx + 1;
      int running = (prepared[startIdx]['words'] as List<String>).length;
      double bestDiff = (running - idealChunkWords).abs();

      int sum = running;
      for (int i = startIdx + 1; i < maxEnd; i++) {
        sum += (prepared[i]['words'] as List<String>).length;
        final diff = (sum - idealChunkWords).abs();
        if (diff <= bestDiff) {
          bestDiff = diff;
          bestEnd = i + 1;
          running = sum;
        } else if (sum > idealChunkWords) {
          break;
        }
      }

      chunks.add(buildChunk(prepared.sublist(startIdx, bestEnd)));
      consumedWords += running;
      startIdx = bestEnd;
    }

    return chunks;
  }

  /// يضمن عدم دمج سورتين في ورد واحد حتى داخل استدعاء الجزء (Juz)
  List<DailyWird> _groupBySurahThenBalance(
    List<dynamic> ayahs,
    String fallbackTitle,
    int fallbackSurahNumber,
    int fallbackJuz,
  ) {
    final grouped = <int, List<Map<String, dynamic>>>{};
    final order = <int>[];

    for (final raw in ayahs) {
      final a = raw as Map<String, dynamic>;
      final sNum = (a['surah'] as Map<String, dynamic>?)?['number'] as int? ?? fallbackSurahNumber;
      if (!grouped.containsKey(sNum)) {
        grouped[sNum] = [];
        order.add(sNum);
      }
      grouped[sNum]!.add(a);
    }

    final result = <DailyWird>[];
    for (final sNum in order) {
      result.addAll(_sliceSingleSurahBalanced(grouped[sNum]!, fallbackTitle, sNum, fallbackJuz));
    }
    return result.isNotEmpty ? result : [WirdRepository.fallbackIkhlas];
  }

  Future<List<SurahMeta>> fetchAllSurahs() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('sanad_surah_list_v3');
    if (cached != null) {
      try {
        final list = jsonDecode(cached) as List<dynamic>;
        return list
            .map((e) => SurahMeta(
                  number: e['number'] as int,
                  name: _clean(e['name'] as String),
                  numberOfAyahs: e['numberOfAyahs'] as int,
                ))
            .toList();
      } catch (_) {}
    }

    try {
      final res = await http
          .get(Uri.parse('https://api.alquran.cloud/v1/surah'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final data = (json['data'] as List<dynamic>);
        await prefs.setString('sanad_surah_list_v3', jsonEncode(data));
        return data
            .map((e) => SurahMeta(
                  number: e['number'] as int,
                  name: _clean(e['name'] as String),
                  numberOfAyahs: e['numberOfAyahs'] as int,
                ))
            .toList();
      }
    } catch (_) {}

    return const [
      SurahMeta(number: 112, name: 'سورة الإخلاص', numberOfAyahs: 4),
      SurahMeta(number: 1, name: 'سورة الفاتحة', numberOfAyahs: 7),
      SurahMeta(number: 2, name: 'سورة البقرة', numberOfAyahs: 286),
      SurahMeta(number: 67, name: 'سورة الملك', numberOfAyahs: 30),
    ];
  }

  /// بيانات السورة أو الجزء كما في المصدر، من الجهاز لو سبق تحميلها.
  Future<Map<String, dynamic>> _fetchRaw(String kind, int number) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'sanad_raw_${kind}_v3_$number';
    String? rawBody = prefs.getString(key);
    if (rawBody == null) {
      final res = await http
          .get(Uri.parse('https://api.alquran.cloud/v1/$kind/$number/quran-uthmani'))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) throw Exception('API Error');
      rawBody = res.body;
      await prefs.setString(key, rawBody);
    }
    return (jsonDecode(rawBody) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
  }

  List<DailyWird> _surahWirds(Map<String, dynamic> data, List<dynamic> ayahs) =>
      _groupBySurahThenBalance(ayahs, _clean(data['name'] as String), data['number'] as int, 1);

  List<DailyWird> _juzWirds(int juz, List<dynamic> ayahs) =>
      _groupBySurahThenBalance(ayahs, 'الجزء ${_toArDigits(juz)}', 0, juz);

  Future<List<DailyWird>> fetchSurahChunks(int surahNumber) async {
    final data = await _fetchRaw('surah', surahNumber);
    return _surahWirds(data, data['ayahs'] as List<dynamic>);
  }

  Future<List<DailyWird>> fetchJuzChunks(int juzNumber) async {
    final data = await _fetchRaw('juz', juzNumber);
    return _juzWirds(juzNumber, data['ayahs'] as List<dynamic>);
  }

  /// أوراد جزء من سورة أو من جزء، بنفس طريقة التقسيم.
  Future<List<DailyWird>> fetchRange(AyahRange range) async {
    final data = range.surah != null ? await _fetchRaw('surah', range.surah!) : await _fetchRaw('juz', range.juz!);
    final all = data['ayahs'] as List<dynamic>;
    final ayahs = all.sublist((range.from - 1).clamp(0, all.length - 1), range.to.clamp(1, all.length));
    return range.surah != null ? _surahWirds(data, ayahs) : _juzWirds(range.juz!, ayahs);
  }

  /// «البقرة · آية ١٤٢» لكل آية في الجزء بالترتيب.
  Future<List<String>> juzAyahLabels(int juz) async => [
        for (final a in (await _fetchRaw('juz', juz))['ayahs'] as List<dynamic>)
          '${_clean(a['surah']['name'] as String)} · آية ${_toArDigits(a['numberInSurah'] as int)}',
      ];
}
