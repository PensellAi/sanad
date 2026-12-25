import 'dart:io' show Platform;
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'error_reporter.dart';

/// مشغّل واحد لكل التطبيق. صوت الودجت يعمل في خدمة منفصلة (WidgetAudioService.kt)،
/// ونظام «تركيز الصوت» في أندرويد يضمن أن يعمل واحد منهما فقط.
class SanadAudioService {
  SanadAudioService._();
  static final SanadAudioService instance = SanadAudioService._();
  @visibleForTesting
  factory SanadAudioService.forTest() => SanadAudioService._();

  late final AudioPlayer _player = _createPlayer();
  final ValueNotifier<bool> isPlaying = ValueNotifier(false);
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
    final url = 'https://cdn.islamic.network/quran/audio/128/ar.alafasy/${_currentAyahs[_index]}.mp3';
    try {
      await _player.setUrl(url).timeout(const Duration(seconds: 20));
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
        return stop();
      }
      if (_failures.isEven) return _playNext();
      await Future<void>.delayed(const Duration(seconds: 1));
      if (run == _run) await _playCurrent(run);
    }
  }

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
