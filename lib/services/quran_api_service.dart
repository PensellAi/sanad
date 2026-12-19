import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/wird_plan.dart';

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

  String _clean(String s) {
    return s
        .replaceAll(RegExp(r'[\u06D6-\u06ED\u0670\u06DF\u06E0\u06E2\u06E5\u06E6]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _toArDigits(int n) {
    const ar = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return n.toString().split('').map((c) {
      final code = c.codeUnitAt(0) - 48;
      return (code >= 0 && code <= 9) ? ar[code] : c;
    }).join();
  }

  List<FourLineWird> _sliceAyahsToFourLines(
    List<dynamic> ayahs,
    String fallbackTitle,
    int fallbackSurahNumber,
    int fallbackJuz,
  ) {
    final tokens = <Map<String, dynamic>>[];
    for (final raw in ayahs) {
      final a = raw as Map<String, dynamic>;
      final surahMap = a['surah'] as Map<String, dynamic>?;
      final sTitle = surahMap != null ? _clean(surahMap['name'] as String) : fallbackTitle;
      final sNum = surahMap != null ? (surahMap['number'] as int) : fallbackSurahNumber;
      final page = (a['page'] as int?) ?? 1;
      final juz = (a['juz'] as int?) ?? fallbackJuz;
      final globalNum = (a['number'] as int?) ?? 1;
      final numInSurah = (a['numberInSurah'] as int?) ?? 1;

      final words = _clean((a['text'] as String?) ?? '')
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty);
      for (final w in words) {
        tokens.add({
          'word': w,
          'page': page,
          'juz': juz,
          'surahTitle': sTitle,
          'surahNumber': sNum,
          'globalNum': globalNum,
        });
      }
      tokens.add({
        'ayah': _toArDigits(numInSurah),
        'page': page,
        'juz': juz,
        'surahTitle': sTitle,
        'surahNumber': sNum,
        'globalNum': globalNum,
      });
    }

    final lines = <List<Map<String, dynamic>>>[];
    var curLine = <Map<String, dynamic>>[];
    var wordsInLine = 0;

    for (final tok in tokens) {
      curLine.add(tok);
      if (tok.containsKey('word')) wordsInLine++;
      if (wordsInLine >= 9 && (tok.containsKey('ayah') || wordsInLine >= 10)) {
        lines.add(curLine);
        curLine = [];
        wordsInLine = 0;
      }
    }
    if (curLine.isNotEmpty) lines.add(curLine);

    final chunks = <FourLineWird>[];
    for (var i = 0; i < lines.length; i += 4) {
      final slice = lines.sublist(i, (i + 4).clamp(0, lines.length));
      while (slice.length < 4) {
        slice.add([]);
      }
      Map<String, dynamic>? first;
      final globals = <int>[];
      for (final l in slice) {
        for (final t in l) {
          first ??= t;
          final g = t['globalNum'] as int?;
          if (g != null && !globals.contains(g)) globals.add(g);
        }
      }
      chunks.add(
        FourLineWird(
          surahTitle: (first?['surahTitle'] as String?) ?? fallbackTitle,
          surahNumber: (first?['surahNumber'] as int?) ?? fallbackSurahNumber,
          pageNumber: (first?['page'] as int?) ?? 1,
          juzNumber: (first?['juz'] as int?) ?? fallbackJuz,
          globalAyahStart: globals.isNotEmpty ? globals.first : 1,
          globalAyahCount: globals.isNotEmpty ? globals.length : 1,
          lines: slice
              .map((l) => l
                  .map((t) => t.containsKey('ayah')
                      ? AyahToken.ayah(t['ayah'] as String)
                      : AyahToken.word(t['word'] as String))
                  .toList())
              .toList(),
        ),
      );
    }
    return chunks.isNotEmpty ? chunks : [WirdRepository.fallbackIkhlas];
  }

  Future<List<SurahMeta>> fetchAllSurahs() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('sanad_surah_list_v1');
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
        await prefs.setString('sanad_surah_list_v1', jsonEncode(data));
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

  Future<List<FourLineWird>> fetchSurahChunks(int surahNumber) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'sanad_raw_surah_$surahNumber';
    String? rawBody = prefs.getString(key);

    if (rawBody == null) {
      final res = await http
          .get(Uri.parse('https://api.alquran.cloud/v1/surah/$surahNumber/quran-uthmani'))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) throw Exception('API Error');
      rawBody = res.body;
      await prefs.setString(key, rawBody);
    }

    final json = jsonDecode(rawBody) as Map<String, dynamic>;
    final data = json['data'] as Map<String, dynamic>;
    return _sliceAyahsToFourLines(
      data['ayahs'] as List<dynamic>,
      _clean(data['name'] as String),
      data['number'] as int,
      1,
    );
  }

  Future<List<FourLineWird>> fetchJuzChunks(int juzNumber) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'sanad_raw_juz_$juzNumber';
    String? rawBody = prefs.getString(key);

    if (rawBody == null) {
      final res = await http
          .get(Uri.parse('https://api.alquran.cloud/v1/juz/$juzNumber/quran-uthmani'))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) throw Exception('API Error');
      rawBody = res.body;
      await prefs.setString(key, rawBody);
    }

    final json = jsonDecode(rawBody) as Map<String, dynamic>;
    final data = json['data'] as Map<String, dynamic>;
    return _sliceAyahsToFourLines(
      data['ayahs'] as List<dynamic>,
      'الجزء ${_toArDigits(juzNumber)}',
      0,
      juzNumber,
    );
  }
}
