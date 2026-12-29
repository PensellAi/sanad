import 'dart:io' show Platform;
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../models/quran_meta.dart';
import '../models/reciter.dart';
import 'audio_store.dart';
import 'error_reporter.dart';

/// نفس التلاوة على سيرفر تاني، لو الأول واقف.
String otherAudioSource(Reciter reciter, int ayah) {
  if (reciter.folder == null) return reciter.saveUrl(ayah);
  var surah = 0, n = ayah;
  while (n > surahAyahCounts[surah]) {
    n -= surahAyahCounts[surah++];
  }
  return 'https://verses.quran.com/${reciter.folder}/mp3/${'${surah + 1}'.padLeft(3, '0')}${'$n'.padLeft(3, '0')}.mp3';
}

/// مشغّل واحد لكل التطبيق. صوت الودجت يعمل في خدمة منفصلة (WidgetAudioService.kt)،
/// ونظام «تركيز الصوت» في أندرويد يضمن أن يعمل واحد منهما فقط.
class SanadAudioService {
  SanadAudioService._([AudioStore? store]) : store = store ?? AudioStore.instance;
  static final SanadAudioService instance = SanadAudioService._();
  @visibleForTesting
  factory SanadAudioService.forTest([AudioStore? store]) => SanadAudioService._(store);

  final AudioStore store;

  late final AudioPlayer _player = _createPlayer();
  final ValueNotifier<bool> isPlaying = ValueNotifier(false);

  /// الآية التي تُقرأ الآن، أو 0.
  final ValueNotifier<int> current = ValueNotifier(0);
  List<int> _currentAyahs = [];
  int _index = 0;
  VoidCallback? _onEnd;
  int _run = 0; // يزيد مع كل تشغيل أو إيقاف، فيتجاهل ما بقي من التشغيل السابق

  @visibleForTesting
  static AudioPlayer Function() newPlayer = AudioPlayer.new;

  AudioPlayer _createPlayer() {
    final player = newPlayer();
    player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed && isPlaying.value) _playNext();
    });
    // توقف من الخارج: تشغيل الودجت، مكالمة، أو خلع السماعة
    player.playingStream.listen((playing) {
      if (!playing && isPlaying.value && _started) stop();
    });
    return player;
  }

  /// لم تعمل أي آية: لا يوجد إنترنت والتلاوة غير محفوظة على الجهاز.
  VoidCallback? onUnavailable;

  bool _started = false;
  int _failures = 0;

  Future<void> _playNext() async {
    if (_index + 1 < _currentAyahs.length) {
      _index++;
    } else if (_onEnd != null) {
      return _onEnd!(); // يبقى isPlaying = true حتى يبدأ الورد التالي
    } else {
      _index = 0;
    }
    await _playCurrent(_run);
  }

  Future<void> _playCurrent(int run) async {
    final ayah = _currentAyahs[_index], saved = store.pathOf(ayah);
    current.value = ayah;
    try {
      await (saved != null
              ? _player.setFilePath(saved)
              : _player.setUrl(_failures.isOdd ? otherAudioSource(store.reciter, ayah) : store.reciter.url(ayah)))
          .timeout(const Duration(seconds: 20));
      if (run != _run) return;
      _started = true;
      _failures = 0;
      await _player.play();
    } catch (e) {
      if (run != _run) return;
      // آية لم تُحمّل: محاولة ثانية، ثم نكمل بالتي بعدها، ونتوقف بعد ٣ آيات ورا بعض (الخدمة واقفة أو لا يوجد إنترنت)
      _started = false;
      if (++_failures >= 6) {
        reportError('audio', e);
        onUnavailable?.call();
        return stop();
      }
      if (_failures.isEven) return _playNext();
      await Future<void>.delayed(const Duration(seconds: 1));
      if (run == _run) await _playCurrent(run);
    }
  }

  @visibleForTesting
  Future<void> endForTest() async => _onEnd?.call();

  /// رقم التشغيل الحالي: يتغير مع كل تشغيل أو إيقاف.
  int get run => _run;

  /// يشغّل الآيات بالترتيب، ثم ينادي [onEnd]، أو يكررها لو لم يُحدَّد.
  Future<void> play(List<int> globalAyahNumbers, {VoidCallback? onEnd}) async {
    if (globalAyahNumbers.isEmpty) return;
    _currentAyahs = List<int>.from(globalAyahNumbers);
    _index = 0;
    _onEnd = onEnd;
    _started = false;
    if (!isPlaying.value) _failures = 0;
    isPlaying.value = true;
    await _playCurrent(++_run);
  }

  Future<void> stop() async {
    _run++;
    _started = false;
    if (!isPlaying.value) return;
    isPlaying.value = false;
    current.value = 0;
    try {
      await _player.stop();
    } catch (_) {}
  }

  /// قبل فتح المايك: يوقف صوت التطبيق وصوت الودجت، حتى لا يسمع المايك القارئ.
  Future<void> silenceAll() async {
    await stop();
    try {
      if (!Platform.isAndroid) return;
      final session = await AudioSession.instance;
      await session.setActive(true);
      await session.setActive(false);
    } catch (_) {}
  }
}
