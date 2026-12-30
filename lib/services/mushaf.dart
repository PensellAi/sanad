import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'error_reporter.dart';
import 'quran_api_service.dart';

/// كلمة في سطر من المصحف، أو رقم آية ([word] = -1).
class MushafToken {
  final String glyph; // رمزها في خط الصفحة
  final int ayah;
  final int word;
  const MushafToken(this.glyph, this.ayah, this.word);
  bool get isEnd => word < 0;
}

class MushafLine {
  final int surah; // عنوان سورة، أو 0
  final bool basmalah;
  final bool centered;
  final List<MushafToken> tokens;
  const MushafLine({this.surah = 0, this.basmalah = false, this.centered = false, this.tokens = const []});
}

class MushafPage {
  final int number;
  final double width; // عرض أطول سطر، بحجم الخط
  final List<MushafLine> lines;
  const MushafPage(this.number, this.width, this.lines);
}

/// ترتيب كلمات مصحف المدينة في صفحاته (المقابل: «صفحة المصحف» في index.html).
/// ترتيب الكلمات هو نفس كلمات التطبيق بالظبط، ويراجعه test/mushaf_test.dart.
class Mushaf {
  final List<List<dynamic>> _raw;
  final List<Map<String, dynamic>> _ayahs;
  final List<(int, int)> _starts = []; // أول آية وأول كلمة في كل صفحة
  final List<int> _ayahPage = List.filled(6238, 1);
  final List<double> _ayahLines = List.filled(6238, 0);

  Mushaf._(this._raw, this._ayahs) {
    var ayah = 1, word = 0;
    for (final (i, page) in _raw.indexed) {
      _starts.add((ayah, word));
      for (final line in page.skip(1).cast<String>()) {
        if (line[0] == '#' || line[0] == '*') continue;
        final all = line.replaceFirst('=', '').split(' ');
        for (final t in all) {
          _ayahLines[ayah] += 1 / all.length;
          if (t[0] == '|') {
            ayah++;
            word = 0;
          } else {
            if (word == 0) _ayahPage[ayah] = i + 1;
            word++;
          }
        }
      }
    }
  }

  /// null حتى يكتمل التحميل.
  static Mushaf? instance;
  static Future<Mushaf>? _loading;

  static Future<Mushaf> load() => _loading ??= () async {
        try {
          final data = await rootBundle.load('assets/quran/mushaf-v1.json');
          final raw = jsonDecode(utf8.decode(Uint8List.sublistView(data)))['pages'] as List<dynamic>;
          return instance = Mushaf._(raw.cast<List<dynamic>>(), await QuranApiService.instance.allAyahs());
        } catch (e) {
          _loading = null;
          rethrow;
        }
      }();

  static const pageCount = 604;

  /// سطور المصحف التي تملؤها هذه الآيات، ونسبتها من المصحف كله (المقابل: memorizedReport في index.html).
  /// ليست نسبة من عدد الآيات: آيات جزء عمّ قصيرة، فعدّها يكبّر النسبة.
  (int lines, double percent) memorized(Iterable<int> ayahs) {
    var lines = 0.0;
    for (final a in ayahs.toSet()) {
      if (a > 0 && a < 6237) lines += _ayahLines[a];
    }
    return ((lines + 1e-6).floor(), lines / _ayahLines.fold(0.0, (a, b) => a + b) * 100);
  }

  double linesOf(Iterable<int> ayahs) => ayahs.fold(0.0, (n, a) => n + _ayahLines[a]);

  int pageOf(int ayah) => ayah > 0 && ayah < 6237 ? _ayahPage[ayah] : 1;

  /// الآية الطويلة قد تكمل في الصفحة التالية.
  int pageOfWord(int ayah, int word) {
    var p = pageOf(ayah);
    while (p < pageCount && _starts[p].$1 == ayah && _starts[p].$2 <= word) {
      p++;
    }
    return p;
  }

  final Map<int, MushafPage> _pages = {};

  MushafPage page(int number) => _pages[number] ??= () {
        final raw = _raw[number - 1];
        var (ayah, word) = _starts[number - 1];
        return MushafPage(number, (raw[0] as num).toDouble(), [
          for (final line in raw.skip(1).cast<String>())
            if (line[0] == '#')
              MushafLine(surah: int.parse(line.substring(1)))
            else if (line[0] == '*')
              const MushafLine(basmalah: true)
            else
              MushafLine(centered: line[0] == '=', tokens: [
                for (final t in line.replaceFirst('=', '').split(' '))
                  if (t[0] == '|') () {
                    word = 0;
                    return MushafToken(t.substring(1), ayah++, -1);
                  }() else MushafToken(t, ayah, word++),
              ]),
        ]);
      }();

  final Map<int, List<String>> _words = {};

  /// كلمة كما يعرضها التطبيق: بديل خط المصحف لو لم ينزل بعد.
  String plain(MushafToken t) => t.isEnd
      ? '﴿${QuranApiService.arDigits(_ayahs[t.ayah - 1]['numberInSurah'] as int)}﴾'
      : (_words[t.ayah] ??= QuranApiService.instance.wordsOf(_ayahs[t.ayah - 1]))[t.word];

  String surahName(int surah) => QuranApiService.instance.cleanName(
      _ayahs.firstWhere((a) => a['surah']['number'] == surah)['surah']['name'] as String);

  /// اسم السورة في أول الصفحة، والجزء.
  (String, int) header(int page) {
    final a = _ayahs[_starts[page - 1].$1 - 1];
    return (QuranApiService.instance.cleanName(a['surah']['name'] as String), a['juz'] as int);
  }
}

/// خط لكل صفحة. ينزل أول مرة من موقع سند، ويبقى على الموبايل.
class MushafFonts {
  MushafFonts({Directory? directory, this.fetch = _httpFetch}) : _dir = directory;
  static MushafFonts instance = MushafFonts();

  final Future<Uint8List> Function(int page) fetch;
  Directory? _dir;
  final Map<int, Future<String>> _loaded = {};

  Future<void> init() async {
    try {
      final dir = _dir ?? Directory('${(await getApplicationSupportDirectory()).path}/mushaf');
      await dir.create(recursive: true);
      _dir = dir;
    } catch (e) {
      reportError('mushaf folder', e);
    }
  }

  static const _sources = [
    'https://pensellai.github.io/sanad/assets/mushaf/',
    'https://raw.githubusercontent.com/PensellAi/sanad/main/assets/mushaf/',
  ];

  static Future<Uint8List> _httpFetch(int page) async {
    Object? error;
    for (final source in _sources) {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
      try {
        final res = await (await client.getUrl(Uri.parse('${source}p$page.ttf'))).close().timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
        final out = BytesBuilder(copy: false);
        await for (final part in res.timeout(const Duration(seconds: 20))) {
          out.add(part);
        }
        final bytes = out.takeBytes();
        if (!complete(bytes)) throw const HttpException('incomplete');
        return bytes;
      } catch (e) {
        error = e;
      } finally {
        client.close(force: true);
      }
    }
    throw error!;
  }

  /// ملف خط كامل: كل جداوله داخل حجمه.
  static bool complete(Uint8List b) {
    if (b.length < 12) return false;
    final d = ByteData.sublistView(b);
    if (d.getUint32(0) != 0x00010000) return false;
    final tables = d.getUint16(4);
    if (b.length < 12 + tables * 16) return false;
    for (var i = 0; i < tables; i++) {
      if (d.getUint32(20 + i * 16) + d.getUint32(24 + i * 16) > b.length) return false;
    }
    return tables > 0;
  }

  File? _file(int page) => _dir == null ? null : File('${_dir!.path}/p$page.ttf');

  Future<Uint8List> _bytes(int page) async {
    final file = _file(page);
    if (file != null && await file.exists()) {
      final saved = await file.readAsBytes();
      if (complete(saved)) return saved;
    }
    final bytes = await fetch(page);
    if (file != null) {
      try {
        final part = File('${file.path}.part');
        await part.writeAsBytes(bytes, flush: true);
        await part.rename(file.path);
      } catch (e) {
        reportError('mushaf font not saved', e); // لا توجد مساحة: نعرضها الآن على الأقل
      }
    }
    return bytes;
  }

  /// اسم خط الصفحة بعد أن يجهز. يرمي خطأ بدون نت لو لم ينزل قبل كده.
  Future<String> family(int page) => _loaded[page] ??= () async {
        try {
          final bytes = await _bytes(page);
          final name = 'mushaf$page';
          await (FontLoader(name)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
          return name;
        } catch (_) {
          unawaited(_loaded.remove(page));
          rethrow;
        }
      }();

  int _job = 0;

  /// صفحات الأوراد الجاية: تنزل وحدها في الخلفية، بدون إزعاج لو لم يوجد نت.
  Future<void> keepReady(Iterable<int> ayahs) async {
    if (_dir == null) return;
    final job = ++_job;
    try {
      final mushaf = await Mushaf.load();
      final pages = {for (final a in ayahs) ...[mushaf.pageOf(a), mushaf.pageOf(a + 1)]};
      for (final p in pages) {
        if (job != _job) return;
        if (!await _file(p)!.exists()) await _bytes(p);
      }
    } catch (_) {}
  }
}
