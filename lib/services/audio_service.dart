import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

class SanadAudioService {
  SanadAudioService._();
  static final SanadAudioService instance = SanadAudioService._();

  final AudioPlayer _player = AudioPlayer();
  final ValueNotifier<bool> isPlaying = ValueNotifier(false);
  List<int> _currentAyahs = [];
  int _index = 0;
  bool _loop = true;
  bool _initialized = false;

  void _ensureListener() {
    if (_initialized) return;
    _initialized = true;
    _player.processingStateStream.listen((state) async {
      if (state == ProcessingState.completed && isPlaying.value) {
        if (_index + 1 < _currentAyahs.length) {
          _index++;
          await _playCurrent();
        } else if (_loop && _currentAyahs.isNotEmpty) {
          _index = 0;
          await _playCurrent();
        } else {
          await stop();
        }
      }
    });
  }

  Future<void> _playCurrent() async {
    if (_currentAyahs.isEmpty) return;
    final globalId = _currentAyahs[_index];
    final url = 'https://cdn.islamic.network/quran/audio/128/ar.alafasy/$globalId.mp3';
    try {
      await _player.setUrl(url);
      await _player.play();
    } catch (_) {
      await stop();
    }
  }

  Future<void> togglePlayAyahs(List<int> globalAyahNumbers, {bool loop = true}) async {
    _ensureListener();
    if (isPlaying.value) {
      await stop();
      return;
    }
    if (globalAyahNumbers.isEmpty) return;
    _currentAyahs = List<int>.from(globalAyahNumbers);
    _index = 0;
    _loop = loop;
    isPlaying.value = true;
    await _playCurrent();
  }

  Future<void> stop() async {
    isPlaying.value = false;
    try {
      await _player.stop();
    } catch (_) {}
  }
}
