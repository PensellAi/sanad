import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../models/wird_plan.dart';
import '../services/audio_service.dart';
import '../services/recitation_matcher.dart';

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

  // المايك يعيد إرسال النص كاملاً مع كل تحديث، فنحسب دائماً من نقطة بداية ثابتة
  // حتى لا تُحتسب الكلمة نفسها أكثر من مرة.
  late RecitationMatcher _matcher = RecitationMatcher(widget.wird.allWords);
  int _baseWord = 0;
  int _baseToken = 0;
  int _heardTokens = 0;

  @override
  void didUpdateWidget(covariant RecitationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wird.displayText != widget.wird.displayText) {
      _stopListening();
      _matcher = RecitationMatcher(widget.wird.allWords);
      setState(() {
        _revealedCount = 0;
        _hintsLeft = 3;
        _peekIndex = null;
        _lastHeard = '';
      });
    }
  }

  Future<void> _startSession() async {
    final total = widget.wird.allWords.length;
    if (_revealedCount >= total) return;
    _baseWord = _revealedCount;
    _baseToken = 0;
    _heardTokens = 0;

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
        var spoken = RecitationMatcher.tokenize(text);
        if (widget.wird.showBasmalah) spoken = RecitationMatcher.skipBasmalah(spoken);
        _heardTokens = spoken.length;
        final cur = _matcher.advance(spoken.skip(_baseToken).toList(), _baseWord);
        if (cur > _revealedCount) {
          setState(() {
            _revealedCount = cur;
            _peekIndex = null;
          });
          if (_revealedCount >= total) {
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
    _baseWord = _revealedCount;
    _baseToken = _heardTokens;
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
