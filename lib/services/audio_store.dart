import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../models/reciter.dart';
import 'error_reporter.dart';

typedef AudioDownload = ({int done, int total});

/// التلاوة المحفوظة على الجهاز، للتشغيل بدون إنترنت.
/// WidgetAudioService.kt يقرأ نفس الملفات: quran_audio/<رقم الآية>.mp3 للعفاسي، و quran_audio/<القارئ>/ لغيره.
class AudioStore {
  AudioStore({Directory? directory, this.fetch = _httpFetch}) : _root = directory;
  static final AudioStore instance = AudioStore();

  /// ينزّل آية إلى ملف. يرمي خطأ لو لم يكتمل.
  final Future<void> Function(String url, File to) fetch;

  Directory? _root; // كل القرّاء
  Directory? _dir; // القارئ المختار
  Reciter reciter = Reciter.all.first;
  final Set<int> _saved = {};

  /// التنزيل الذي طلبه المستخدم، أو null.
  final ValueNotifier<AudioDownload?> download = ValueNotifier(null);

  /// عدد الآيات المحفوظة.
  final ValueNotifier<int> savedCount = ValueNotifier(0);

  Future<void> init() async {
    try {
      _root ??= Directory('${(await getApplicationSupportDirectory()).path}/quran_audio');
      await _scan();
    } catch (e) {
      reportError('audio folder', e);
    }
  }

  /// كل قارئ له ملفاته: الرجوع لقارئ سابق يجدها كما هي.
  Future<void> useReciter(Reciter next) async {
    if (next.id == reciter.id) return;
    cancel();
    reciter = next;
    if (_root != null) await _scan();
  }

  Future<void> _scan() async {
    final wanted = reciter, found = <int>{};
    _dir = null;
    _saved.clear();
    savedCount.value = 0;
    try {
      final dir = wanted.id == Reciter.defaultId ? _root! : Directory('${_root!.path}/${wanted.id}');
      await dir.create(recursive: true);
      await for (final f in dir.list()) {
        final name = f.uri.pathSegments.last;
        final ayah = int.tryParse(name.replaceFirst('.mp3', ''));
        if (name.endsWith('.mp3') && ayah != null) {
          found.add(ayah);
        } else if (name.endsWith('.part')) {
          await f.delete(); // تنزيل انقطع في مرة سابقة
        }
      }
      if (wanted.id != reciter.id) return;
      _dir = dir;
      _saved.addAll(found);
      savedCount.value = _saved.length;
    } catch (e) {
      _dir = null;
      reportError('audio folder', e);
    }
  }

  bool has(int ayah) => _saved.contains(ayah);
  String? pathOf(int ayah) => has(ayah) ? '${_dir!.path}/$ayah.mp3' : null;

  static Future<void> _httpFetch(String url, File to) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      await res.timeout(const Duration(seconds: 20)).pipe(to.openWrite());
      if (res.contentLength > 0 && await to.length() != res.contentLength) throw const HttpException('incomplete');
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _save(int ayah) async {
    final dir = _dir;
    if (dir == null) throw const FileSystemException('no audio folder');
    final part = File('${dir.path}/$ayah.part');
    try {
      await fetch(reciter.saveUrl(ayah), part);
      await part.rename('${dir.path}/$ayah.mp3');
    } catch (_) {
      if (await part.exists()) await part.delete();
      rethrow;
    }
    if (dir != _dir) return; // المستخدم غيّر القارئ أثناء التنزيل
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
    if (_root != null) {
      await for (final f in _root!.list(recursive: true)) {
        if (f is File) sum += await f.length();
      }
    }
    return sum;
  }

  Future<void> deleteAll() async {
    cancel();
    _saved.clear();
    if (_root != null) {
      await for (final f in _root!.list(recursive: true)) {
        if (f is File) await f.delete();
      }
    }
    savedCount.value = 0;
  }
}
