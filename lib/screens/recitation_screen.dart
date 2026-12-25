import 'package:flutter/material.dart';
import '../models/wird_plan.dart';
import '../models/wird_source.dart';
import '../services/audio_service.dart';
import '../services/recitation_listener.dart';
import '../services/recitation_matcher.dart';
import 'range_picker.dart';
import 'wird_navigation.dart';

class RecitationScreen extends StatefulWidget {
  final DailyWird wird;
  final WirdNavigation nav;
  final bool loading;
  final VoidCallback onTogglePlay;
  final bool repeatOne;
  final ValueChanged<bool> onRepeatOne;
  final Future<void> Function(RangesSource source, {required bool play}) onOpenRange;
  final Future<void> Function({required bool selfRevealed}) onCompleted;

  const RecitationScreen({
    super.key,
    required this.wird,
    required this.nav,
    required this.loading,
    required this.onTogglePlay,
    required this.repeatOne,
    required this.onRepeatOne,
    required this.onOpenRange,
    required this.onCompleted,
  });

  @override
  State<RecitationScreen> createState() => _RecitationScreenState();
}

class _RecitationScreenState extends State<RecitationScreen> with WidgetsBindingObserver {
  late final RecitationListener _mic = RecitationListener(
    onSession: _onSession,
    onHeard: _onHeard,
    onStopped: (message) {
      if (!mounted) return;
      setState(() {
        _listening = false;
        _byHand = _mic.needsInternet;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    },
  );

  int _revealedCount = 0;
  int _hintsLeft = 3;
  int? _peekIndex;
  bool _listening = false;
  bool _byHand = false; // بدون نت ولا مايك: المستخدم يسمّع ويكشف الكلمات بنفسه
  bool _selfRevealed = false; // ورد كُشف باليد لا يدخل في نقاط الترتيب (مثل الويب)
  String _pendingWords = ''; // ما سُمع ولم ينزل مكانه بعد
  Set<int> _unsure = {};

  // المايك يعيد إرسال النص كاملاً مع كل تحديث، فنحسب دائماً من نقطة بداية ثابتة
  // حتى لا تُحتسب الكلمة نفسها أكثر من مرة.
  late RecitationMatcher _matcher = RecitationMatcher(widget.wird.allWords);
  int _baseWord = 0;
  int _baseToken = 0;
  int _heardTokens = 0;
  bool _resumed = false; // جلسة مايك تالية في نفس التسميع

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _stopListening();
  }

  @override
  void didUpdateWidget(covariant RecitationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wird.globalAyahNumbers.first != widget.wird.globalAyahNumbers.first ||
        oldWidget.wird.displayText != widget.wird.displayText) {
      _stopListening();
      _matcher = RecitationMatcher(widget.wird.allWords);
      setState(() {
        _revealedCount = 0;
        _hintsLeft = 3;
        _peekIndex = null;
        _pendingWords = '';
        _unsure = {};
        _selfRevealed = false;
      });
    }
  }

  void _revealByHand() {
    if (_revealedCount >= widget.wird.allWords.length) return;
    SanadAudioService.instance.stop();
    setState(() {
      _selfRevealed = true;
      _revealedCount++;
    });
  }

  void _onSession() {
    _baseWord = _revealedCount;
    _baseToken = 0;
    _heardTokens = 0;
    if (mounted) setState(() => _pendingWords = '');
  }

  void _onHeard(List<String> alternates) {
    if (!mounted) return;
    Heard? best;
    var pending = '';
    for (final text in alternates.take(5)) {
      final raw = RecitationMatcher.rawWords(text);
      final tokens = RecitationMatcher.tokenize(text);
      final skip = RecitationMatcher.prefaceLength(tokens, basmalah: widget.wird.showBasmalah) + _baseToken;
      final heard = _matcher.advance(tokens.skip(skip).toList(), _baseWord, resumed: _resumed && _baseToken == 0);
      if (best == null) _heardTokens = tokens.length - (skip - _baseToken);
      if (best != null && heard.words <= best.words) continue;
      best = heard;
      final rest = raw.skip(skip + heard.used).toList();
      pending = rest.skip(rest.length > 10 ? rest.length - 10 : 0).join(' ');
    }
    if (best == null) return;
    final total = widget.wird.allWords.length;
    setState(() {
      _pendingWords = pending;
      if (best!.words < _revealedCount) return;
      if (best.words > _revealedCount) _peekIndex = null;
      _revealedCount = best.words;
      _unsure = {..._unsure.where((w) => w < _baseWord), ...best.unsure};
    });
    if (_revealedCount >= total) _stopListening();
    _resumed = true;
  }

  Future<void> _toggleListen() async {
    if (_listening) return _stopListening();
    if (_revealedCount >= widget.wird.allWords.length) return;
    setState(() => _listening = true);
    _resumed = false;
    await SanadAudioService.instance.silenceAll();
    if (!mounted || !_listening) return;
    if (await _mic.start() || !mounted) return;
    setState(() => _listening = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تعذّر تشغيل المايك — تأكد من إعطاء صلاحية المايك للتطبيق')),
    );
  }

  Future<void> _stopListening() async {
    if (_listening && mounted) {
      setState(() {
        _listening = false;
        _pendingWords = '';
      });
    }
    await _mic.stop();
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
        _pendingWords = '';
        _unsure = {};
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
    setState(() => _pendingWords = '');
    if (_revealedCount >= total) {
      _stopListening();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mic.stop();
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
        widget.nav,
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
                              color: isPeek || _unsure.contains(idx) ? const Color(0xFF9C7B37) : const Color(0xFF1F2D27),
                            ),
                          ),
                        );
                      }),
                ],
              ),
            ],
          ),
        ),
        if (_unsure.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text(
            'الكلمات الذهبية المايك ما سمعهاش بوضوح — راجعها بنفسك',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF9C7B37), fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
        if (_listening) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F2EE),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              _pendingWords.isEmpty ? 'سامعك… كمّل' : 'سمعتُ: $_pendingWords',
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
                  onPressed: () async {
                    await _stopListening();
                    widget.onTogglePlay();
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
              onPressed: _byHand ? _revealByHand : _toggleListen,
              tooltip: _byHand ? 'اكشف الكلمة الجاية' : null,
              child: Icon(_byHand ? Icons.touch_app : _listening ? Icons.stop : Icons.mic),
            ),
            const SizedBox(width: 18),
            FilledButton.tonal(
              onPressed: _useHint,
              child: Text(_hintsLeft > 0 ? 'تلميح ($_hintsLeft)' : 'إعادة'),
            ),
          ],
        ),
        if (_byHand) ...[
          const SizedBox(height: 12),
          const Text(
            'سمّع بصوتك، واضغط الزرار يكشفلك كل كلمة. حفظك بيتسجل، بس نقطة الترتيب محتاجة المايك.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF5F7069), fontSize: 12, fontWeight: FontWeight.w600),
          ),
          TextButton(onPressed: () => setState(() => _byHand = false), child: const Text('النت رجع؟ ارجع للمايك')),
        ],
        if (_revealedCount >= total && total > 0) ...[
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E4A),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () => widget.onCompleted(selfRevealed: _selfRevealed),
            icon: const Icon(Icons.check_circle_outline),
            label: Text(
              !widget.nav.isToday && widget.nav.onNext == null ? 'ما شاء الله! خلصت، ارجع لورد اليوم' : 'ما شاء الله! ادخل على الورد اللي بعده',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
        const SizedBox(height: 10),
        RepeatOneSwitch(value: widget.repeatOne, onChanged: widget.onRepeatOne),
        const SizedBox(height: 10),
        RangePicker(loading: widget.loading, onOpen: (source, {required play}) async {
          await _stopListening();
          await widget.onOpenRange(source, play: play);
        }),
      ],
    );
  }
}
