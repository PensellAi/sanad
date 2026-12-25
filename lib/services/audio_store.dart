import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'error_reporter.dart';

typedef AudioDownload = ({int done, int total});

/// التلاوة المحفوظة على الجهاز، للتشغيل بدون إنترنت.
/// WidgetAudioService.kt يقرأ نفس الملفات: quran_audio/<رقم الآية>.mp3 داخل ملفات التطبيق.
class AudioStore {
  AudioStore({Directory? directory, this.fetch = _httpFetch}) : _dir = directory;
  static final AudioStore instance = AudioStore();

  /// ينزّل آية إلى ملف. يرمي خطأ لو لم يكتمل.
  final Future<void> Function(int ayah, File to) fetch;

  Directory? _dir;
  final Set<int> _saved = {};

  /// التنزيل الذي طلبه المستخدم، أو null.
  final ValueNotifier<AudioDownload?> download = ValueNotifier(null);

  /// عدد الآيات المحفوظة.
  final ValueNotifier<int> savedCount = ValueNotifier(0);

  Future<void> init() async {
    try {
      final dir = _dir ?? Directory('${(await getApplicationSupportDirectory()).path}/quran_audio');
      await dir.create(recursive: true);
      await for (final f in dir.list()) {
        final name = f.uri.pathSegments.last;
        final ayah = int.tryParse(name.replaceFirst('.mp3', ''));
        if (name.endsWith('.mp3') && ayah != null) {
          _saved.add(ayah);
        } else if (name.endsWith('.part')) {
          await f.delete(); // تنزيل انقطع في مرة سابقة
        }
      }
      _dir = dir;
      savedCount.value = _saved.length;
    } catch (e) {
      _dir = null;
      reportError('audio folder', e);
    }
  }

  bool has(int ayah) => _saved.contains(ayah);
  String? pathOf(int ayah) => has(ayah) ? '${_dir!.path}/$ayah.mp3' : null;

  static Future<void> _httpFetch(int ayah, File to) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      // ٦٤ كيلوبت: نصف الحجم، والفرق لا يكاد يُسمع في التلاوة
      final req = await client.getUrl(Uri.parse('https://cdn.islamic.network/quran/audio/64/ar.alafasy/$ayah.mp3'));
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      await res.timeout(const Duration(seconds: 20)).pipe(to.openWrite());
      if (res.contentLength > 0 && await to.length() != res.contentLength) throw const HttpException('incomplete');
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _save(int ayah) async {
    final part = File('${_dir!.path}/$ayah.part');
    try {
      await fetch(ayah, part);
      await part.rename('${_dir!.path}/$ayah.mp3');
    } catch (_) {
      if (await part.exists()) await part.delete();
      rethrow;
    }
    _saved.add(ayah);
    savedCount.value = _saved.length;
  }

  int _job = 0;

  /// ينزّل الناقص بالترتيب. false = توقف قبل النهاية (إلغاء، أو لا يوجد إنترنت أو مساحة).
  Future<bool> _run(List<int> ayahs, {required int workers, void Function(int done)? onProgress}) async {
    final job = ++_job, queue = ayahs.where((a) => !has(a)).toSet().toList();
    var next = 0, done = ayahs.toSet().length - queue.length, failures = 0;
    onProgress?.call(done);
    Future<void> worker() async {
      while (job == _job && next < queue.length && failures < 3) {
        final ayah = queue[next++];
        for (var attempt = 1; ; attempt++) {
          try {
            await _save(ayah);
            failures = 0;
            if (job == _job) onProgress?.call(++done);
            break;
          } catch (e) {
            if (attempt == 1 && job == _job) {
              await Future<void>.delayed(const Duration(seconds: 1));
              continue;
            }
            failures++;
            break;
          }
        }
      }
    }

    await Future.wait([for (var i = 0; i < workers; i++) worker()]);
    return job == _job && queue.every(has);
  }

  /// أوراد اليوم وما حولها: تنزل وحدها في الخلفية، بدون إزعاج لو لم يوجد إنترنت.
  Future<void> keepReady(List<int> ayahs) async {
    if (_dir == null || download.value != null || ayahs.every(has)) return;
    await _run(ayahs, workers: 1);
  }

  /// تنزيل طلبه المستخدم.
  Future<bool> downloadAll(List<int> ayahs) async {
    if (_dir == null || download.value != null) return false;
    final total = ayahs.toSet().length;
    download.value = (done: 0, total: total);
    try {
      return await _run(ayahs, workers: 3, onProgress: (done) => download.value = (done: done, total: total));
    } finally {
      download.value = null;
    }
  }

  void cancel() => _job++;

  Future<int> sizeInBytes() async {
    var sum = 0;
    if (_dir != null) {
      await for (final f in _dir!.list()) {
        if (f is File) sum += await f.length();
      }
    }
    return sum;
  }

  Future<void> deleteAll() async {
    cancel();
    for (final ayah in _saved.toList()) {
      _saved.remove(ayah);
      final f = File('${_dir!.path}/$ayah.mp3');
      if (await f.exists()) await f.delete();
    }
    savedCount.value = 0;
  }
}
