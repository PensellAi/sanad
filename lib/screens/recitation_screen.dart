import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../models/wird_plan.dart';

class RecitationScreen extends StatefulWidget {
  final FourLineWird wird;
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
  final AudioPlayer _player = AudioPlayer();

  int _revealedCount = 0;
  bool _listening = false;
  bool _playing = false;

  String _normalize(String s) {
    return s
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'), '')
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .trim();
  }

  Future<void> _toggleListen() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    final ok = await _speech.initialize();
    if (!ok) return;
    setState(() => _listening = true);

    final words = widget.wird.allWords.map(_normalize).toList();
    await _speech.listen(
      localeId: 'ar-EG',
      partialResults: true,
      onResult: (result) {
        final spoken = _normalize(result.recognizedWords).split(RegExp(r'\s+'));
        int cur = _revealedCount;
        for (final token in spoken) {
          if (cur >= words.length) break;
          if (token == words[cur] || (words[cur].length >= 3 && token.contains(words[cur]))) {
            cur++;
          }
        }
        if (cur != _revealedCount) {
          setState(() => _revealedCount = cur);
          if (_revealedCount >= words.length) {
            _speech.stop();
            setState(() => _listening = false);
          }
        }
      },
    );
  }

  Future<void> _toggleAudio() async {
    if (_playing) {
      await _player.stop();
      setState(() => _playing = false);
      return;
    }
    setState(() => _playing = true);
    try {
      final url = 'https://cdn.islamic.network/quran/audio/128/ar.alafasy/${widget.wird.globalAyahStart}.mp3';
      await _player.setUrl(url);
      await _player.play();
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  @override
  void dispose() {
    _speech.stop();
    _player.dispose();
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
        // صفحة الأربع سطور الفارغة (تظهر أرقام الآيات فقط حتى تبدأ التسميع)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFCF7),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFC5A059), width: 1.4),
          ),
          child: Column(
            children: [
              for (final line in widget.wird.lines)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0x33C5A059), width: 0.8),
                    ),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tok in line)
                        if (tok.ayahNumber != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFFF7F1E3),
                              border: Border.all(color: const Color(0xFFC5A059)),
                            ),
                            child: Text(
                              tok.ayahNumber!,
                              style: const TextStyle(color: Color(0xFF1B5E4A), fontWeight: FontWeight.bold),
                            ),
                          )
                        else
                          Builder(builder: (_) {
                            final isShown = wordCursor < _revealedCount;
                            wordCursor++;
                            return AnimatedOpacity(
                              duration: const Duration(milliseconds: 300),
                              opacity: isShown ? 1 : 0,
                              child: Text(
                                tok.word!,
                                style: const TextStyle(
                                  fontFamily: 'Amiri',
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF1F2D27),
                                ),
                              ),
                            );
                          }),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filledTonal(
              onPressed: _toggleAudio,
              icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
              tooltip: 'تشغيل الصوت',
            ),
            const SizedBox(width: 16),
            FloatingActionButton.large(
              backgroundColor: const Color(0xFF1B5E4A),
              foregroundColor: Colors.white,
              onPressed: _toggleListen,
              child: Icon(_listening ? Icons.stop : Icons.mic),
            ),
            const SizedBox(width: 16),
            IconButton.filledTonal(
              onPressed: () => setState(() => _revealedCount = 0),
              icon: const Icon(Icons.refresh),
              tooltip: 'إفراغ الصفحة',
            ),
          ],
        ),
        if (_revealedCount >= total) ...[
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B5E4A)),
            onPressed: widget.onCompleted,
            child: const Text('تم التسميع — انتقل للأربع سطور التالية'),
          ),
        ],
      ],
    );
  }
}
