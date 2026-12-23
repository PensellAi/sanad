import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../models/wird_plan.dart';
import '../services/audio_service.dart';

class RecitationScreen extends StatefulWidget {
  final DailyWird wird;
  final Future<void> Function() onCompleted;

  const RecitationScreen({
    super.key,
    required this.wird,
    required this.onCompleted,
  });

  @override
  State<RecitationScreen> createState() => _RecitationScreenState();
}

class _RecitationScreenState extends State<RecitationScreen> {
  final SpeechToText _speech = SpeechToText();

  int _revealedCount = 0;
  int _hintsLeft = 3;
  int? _peekIndex;
  bool _listening = false;
  bool _userWantsListening = false;
  String _lastHeard = '';

  @override
  void didUpdateWidget(covariant RecitationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wird.displayText != widget.wird.displayText) {
      _stopListening();
      setState(() {
        _revealedCount = 0;
        _hintsLeft = 3;
        _peekIndex = null;
        _lastHeard = '';
      });
    }
  }

  String _normalize(String s) {
    return s
        .replaceAll('\u0670', 'ا')
        .replaceAll(RegExp(r'[\u064B-\u065F\u06D6-\u06ED]'), '')
        .replaceAll('ـ', '')
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'[^\u0621-\u064A\s]'), '')
        .trim();
  }

  bool _isFuzzyMatch(String spoken, String expected) {
    if (spoken.isEmpty || expected.isEmpty) return false;
    if (spoken == expected) return true;
    final s = spoken.startsWith('ال') && spoken.length > 3 ? spoken.substring(2) : spoken;
    final e = expected.startsWith('ال') && expected.length > 3 ? expected.substring(2) : expected;
    if (s == e) return true;
    if (e.length >= 2 && (s.contains(e) || e.contains(s))) return true;
    final minLen = s.length < e.length ? s.length : e.length;
    if (minLen >= 2) {
      int same = 0;
      for (int i = 0; i < minLen; i++) {
        if (s[i] == e[i]) same++;
      }
      if (same / (e.isEmpty ? 1 : e.length) >= 0.55) return true;
    }
    return false;
  }

  Future<void> _startSession() async {
    final words = widget.wird.allWords.map(_normalize).toList();
    if (_revealedCount >= words.length) return;

    await _speech.listen(
      localeId: 'ar-EG',
      partialResults: true,
      cancelOnError: false,
      listenFor: const Duration(seconds: 55),
      pauseFor: const Duration(seconds: 6),
      onResult: (result) {
        if (!mounted) return;
        final text = result.recognizedWords;
        setState(() => _lastHeard = text);
        final spoken = _normalize(text).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);

        int cur = _revealedCount;
        for (final tok in spoken) {
          if (cur >= words.length) break;
          if (_isFuzzyMatch(tok, words[cur])) {
            cur++;
          }
        }
        if (cur != _revealedCount) {
          setState(() {
            _revealedCount = cur;
            _peekIndex = null;
          });
          if (_revealedCount >= words.length) {
            _stopListening();
          }
        }
      },
    );
  }

  Future<void> _toggleListen() async {
    if (_listening) {
      await _stopListening();
      return;
    }
    await SanadAudioService.instance.stop();
    final ok = await _speech.initialize(
      onStatus: (status) {
        if (!mounted) return;
        if ((status == 'done' || status == 'notListening') && _userWantsListening) {
          Future.delayed(const Duration(milliseconds: 250), () {
            if (mounted && _userWantsListening) _startSession();
          });
        }
      },
      onError: (_) {
        if (mounted && _userWantsListening) {
          Future.delayed(const Duration(milliseconds: 450), () {
            if (mounted && _userWantsListening) _startSession();
          });
        }
      },
    );
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تشغيل المايك — تأكد من إعطاء صلاحية المايك للتطبيق')),
        );
      }
      return;
    }
    setState(() {
      _listening = true;
      _userWantsListening = true;
    });
    await _startSession();
  }

  Future<void> _stopListening() async {
    _userWantsListening = false;
    await _speech.stop();
    if (mounted) setState(() => _listening = false);
  }

  void _useHint() {
    final total = widget.wird.allWords.length;
    if (_revealedCount >= total) return;
    if (_hintsLeft <= 0) {
      _stopListening();
      setState(() {
        _revealedCount = 0;
        _peekIndex = null;
        _hintsLeft = 3;
        _lastHeard = '';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('استنفدت التلميحات — نعيد الورد من البداية لتثبيت الحفظ')),
      );
      return;
    }
    setState(() {
      _hintsLeft -= 1;
      _revealedCount += 1; // تتحط الكلمة وتثبت حتى لو المستخدم ما نطقهاش
      _peekIndex = null;
    });
    if (_revealedCount >= total) {
      _stopListening();
    }
  }

  @override
  void dispose() {
    _userWantsListening = false;
    _speech.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.wird.allWords.length;
    final pct = total == 0 ? 0.0 : _revealedCount / total;
    int wordCursor = 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        LinearProgressIndicator(
          value: pct,
          minHeight: 8,
          borderRadius: BorderRadius.circular(99),
          color: const Color(0xFF1B5E4A),
          backgroundColor: const Color(0xFFE8F2EE),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFCF7),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFC5A059), width: 1.4),
          ),
          child: Column(
            children: [
              Text(
                widget.wird.surahTitle,
                style: const TextStyle(color: Color(0xFF1B5E4A), fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 6),
              if (widget.wird.showBasmalah) ...[
                const Text(
                  WirdRepository.basmalahText,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: 'Amiri', fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1B5E4A)),
                ),
                const SizedBox(height: 8),
              ],
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 7,
                runSpacing: 8,
                children: [
                  for (final tok in widget.wird.tokens)
                    if (tok.ayahNumber != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFF7F1E3),
                          border: Border.all(color: const Color(0xFFC5A059)),
                        ),
                        child: Text(tok.ayahNumber!, style: const TextStyle(color: Color(0xFF1B5E4A), fontWeight: FontWeight.bold)),
                      )
                    else
                      Builder(builder: (_) {
                        final idx = wordCursor++;
                        final isShown = idx < _revealedCount;
                        final isPeek = _peekIndex == idx;
                        return AnimatedOpacity(
                          duration: const Duration(milliseconds: 280),
                          opacity: isShown ? 1 : (isPeek ? 0.45 : 0),
                          child: Text(
                            tok.word!,
                            style: TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: isPeek ? const Color(0xFF9C7B37) : const Color(0xFF1F2D27),
                            ),
                          ),
                        );
                      }),
                ],
              ),
            ],
          ),
        ),
        if (_lastHeard.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F2EE),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              'سمعتُ: $_lastHeard',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF1B5E4A), fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: SanadAudioService.instance.isPlaying,
              builder: (_, playing, __) {
                return IconButton.filledTonal(
                  onPressed: () {
                    _stopListening();
                    SanadAudioService.instance.togglePlayAyahs(widget.wird.globalAyahNumbers, loop: true);
                  },
                  icon: Icon(playing ? Icons.stop : Icons.play_arrow),
                  tooltip: 'تشغيل الورد',
                );
              },
            ),
            const SizedBox(width: 18),
            FloatingActionButton.large(
              backgroundColor: _listening ? const Color(0xFF9C7B37) : const Color(0xFF1B5E4A),
              foregroundColor: Colors.white,
              onPressed: _toggleListen,
              child: Icon(_listening ? Icons.stop : Icons.mic),
            ),
            const SizedBox(width: 18),
            FilledButton.tonal(
              onPressed: _useHint,
              child: Text(_hintsLeft > 0 ? 'تلميح ($_hintsLeft)' : 'إعادة'),
            ),
          ],
        ),
        if (_revealedCount >= total && total > 0) ...[
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E4A),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: widget.onCompleted,
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('ما شاء الله! انتقل لورد اليوم التالي', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ],
    );
  }
}
