import 'package:flutter/material.dart';
import '../models/wird_plan.dart';
import '../models/wird_source.dart';
import '../services/audio_service.dart';
import '../services/mic_permission.dart';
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
  final Future<void> Function() onQuiz;
  final bool isQuiz;
  final DailyWird? before; // في الاختبار: الآيات التي قبله
  final bool quizScores; // false: أخذ نقاط ٣ اختبارات اليوم
  final VoidCallback? onLeaveQuiz;
  final Future<void> Function({int hints}) onCompleted;

  const RecitationScreen({
    super.key,
    required this.wird,
    required this.nav,
    required this.loading,
    required this.onTogglePlay,
    required this.repeatOne,
    required this.onRepeatOne,
    required this.onOpenRange,
    required this.onQuiz,
    this.isQuiz = false,
    this.before,
    this.quizScores = true,
    this.onLeaveQuiz,
    required this.onCompleted,
  });

  @override
  State<RecitationScreen> createState() => _RecitationScreenState();
}

class _RecitationScreenState extends State<RecitationScreen> with WidgetsBindingObserver {
  late final RecitationListener _mic = RecitationListener(
    onSession: () {
      _progress.newSession();
      if (mounted) setState(() {});
    },
    onHeard: (alternates) {
      if (!mounted) return;
      setState(() => _progress.hear(alternates));
      if (_progress.done) _stopListening();
    },
    onStopped: (message) {
      if (!mounted) return;
      setState(() {
        _listening = false;
        _offline = _mic.needsInternet;
      });
      if (_offline) return; // الرسالة تظهر تحت المايك
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    },
  );

  static const _hints = 3;
  int _hintsLeft = _hints;
  int _usedHints = 0; // تبقى حتى مع الإعادة: الكلمة اتشافت خلاص
  bool _listening = false;
  bool _offline = false; // ضغط على المايك بدون نت، ولا يوجد تعرف صوتي عربي على الموبايل
  bool _micAllowed = true;
  late RecitationProgress _progress = _newProgress();

  RecitationProgress _newProgress() => RecitationProgress(widget.wird.allWords, basmalah: widget.wird.showBasmalah);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkMic();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _stopListening();
    if (state == AppLifecycleState.resumed) _checkMic(); // قد يكون راجعاً من الإعدادات
  }

  Future<void> _checkMic() async {
    final allowed = await MicPermission.allowed();
    if (mounted && allowed != _micAllowed) setState(() => _micAllowed = allowed);
  }

  Future<bool> _askMic() async {
    final allowed = await MicPermission.ask();
    if (mounted) setState(() => _micAllowed = allowed);
    return allowed;
  }

  @override
  void didUpdateWidget(covariant RecitationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wird.globalAyahNumbers.first != widget.wird.globalAyahNumbers.first ||
        oldWidget.wird.displayText != widget.wird.displayText ||
        oldWidget.isQuiz != widget.isQuiz) {
      _stopListening();
      setState(() {
        _progress = _newProgress();
        _hintsLeft = _hints;
        _usedHints = 0;
        _offline = false;
      });
    }
  }

  Future<void> _toggleListen() async {
    if (_listening) return _stopListening();
    if (_progress.done) return;
    if (!_micAllowed && !await _askMic() || !mounted) return;
    setState(() {
      _listening = true;
      _offline = false;
    });
    _progress.begin();
    await SanadAudioService.instance.silenceAll();
    if (!mounted || !_listening) return;
    if (await _mic.start() || !mounted) return;
    setState(() => _listening = false);
    await _checkMic();
    if (!mounted || !_micAllowed) return; // كارت الإذن يظهر تحت المايك
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('المايك ما اشتغلش. جرّب تاني')));
  }

  Future<void> _stopListening() async {
    if (_listening && mounted) {
      setState(() {
        _listening = false;
        _progress.pending = '';
      });
    }
    await _mic.stop();
  }

  void _useHint() {
    if (_progress.done) return;
    if (_hintsLeft <= 0 && !widget.isQuiz) { // الاختبار مرة واحدة من غير إعادة، والتلميح الزيادة يقلل النقاط
      _stopListening();
      setState(() {
        _progress.reset();
        _hintsLeft = _hints;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('استنفدت التلميحات — نعيد الورد من البداية لتثبيت الحفظ')),
      );
      return;
    }
    setState(() {
      _hintsLeft -= 1;
      _usedHints += 1;
      _progress.hint(); // تتحط الكلمة وتثبت حتى لو المستخدم ما نطقهاش
    });
    if (_progress.done) _stopListening();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mic.stop();
    super.dispose();
  }

  List<Widget> _quizHead() {
    final before = widget.before;
    const gold = Color(0xFF9C7B37), green = Color(0xFF1B5E4A);
    return [
      const Text('وقت الاختبار', textAlign: TextAlign.center, style: TextStyle(color: green, fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(
        widget.quizScores
            ? 'من غير تلميح: +٣ نقط · بتلميح واحد: +١\nأكتر من تلميح: من غير نقط'
            : 'أخدت نقط ٣ اختبارات النهارده. ده تدريب ليك من غير نقط.',
        textAlign: TextAlign.center,
        style: const TextStyle(color: gold, fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.6),
      ),
      const SizedBox(height: 12),
      if (before == null)
        const Text('سمّع من أول السورة', textAlign: TextAlign.center, style: TextStyle(color: green, fontWeight: FontWeight.bold))
      else
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFFE8F2EE), borderRadius: BorderRadius.circular(20)),
          child: Column(children: [
            const Text('اللي قبله', style: TextStyle(color: gold, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              before.displayText,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'Amiri', fontSize: 19, fontWeight: FontWeight.w700, height: 1.8, color: Color(0xFF1F2D27)),
            ),
            const SizedBox(height: 8),
            const Text('كمّل من بعد كده', style: TextStyle(color: green, fontSize: 13, fontWeight: FontWeight.bold)),
          ]),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final total = _progress.total;
    final pct = total == 0 ? 0.0 : _progress.revealed / total;
    int wordCursor = 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.isQuiz) ..._quizHead() else ...[
          widget.nav,
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF9C7B37), side: const BorderSide(color: Color(0xFFC5A059))),
            onPressed: widget.loading ? null : () async {
              await _stopListening();
              await widget.onQuiz();
            },
            icon: const Icon(Icons.casino_outlined),
            label: const Text('ابدأ اختبار مفاجئ من محفوظك', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
        const SizedBox(height: 10),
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
                        final isShown = idx < _progress.revealed;
                        return AnimatedOpacity(
                          duration: const Duration(milliseconds: 280),
                          opacity: isShown ? 1 : 0,
                          child: Text(
                            tok.word!,
                            style: TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: _progress.unsure.contains(idx) ? const Color(0xFF9C7B37) : const Color(0xFF1F2D27),
                            ),
                          ),
                        );
                      }),
                ],
              ),
            ],
          ),
        ),
        if (_progress.unsure.isNotEmpty) ...[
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
              _progress.pending.isEmpty ? 'سامعك… كمّل' : 'سمعتُ: ${_progress.pending}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF1B5E4A), fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!widget.isQuiz) ValueListenableBuilder<bool>(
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
              onPressed: _toggleListen,
              child: Icon(_listening ? Icons.stop : Icons.mic),
            ),
            const SizedBox(width: 18),
            FilledButton.tonal(
              onPressed: _useHint,
              child: Text(widget.isQuiz ? 'تلميح' : _hintsLeft > 0 ? 'تلميح ($_hintsLeft)' : 'إعادة'),
            ),
          ],
        ),
        if (!_micAllowed) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F1E3),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x55C5A059)),
            ),
            child: Column(children: [
              const Text(
                'سند محتاج إذن المايك عشان يسمع تسميعك. صوتك بيتحوّل لكلام بس، وسند مش بيسجله.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF1F2D27), fontSize: 13, fontWeight: FontWeight.w700, height: 1.6),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B5E4A)),
                onPressed: _askMic,
                icon: const Icon(Icons.mic),
                label: const Text('اسمح بالمايك', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 4),
              const Text(
                'لو فتحتلك صفحة الإعدادات: الأذونات ← الميكروفون ← السماح',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: Color(0xFF5F7069)),
              ),
            ]),
          ),
        ],
        if (_offline) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F1E3),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x55C5A059)),
            ),
            child: Column(children: [
              Text(
                'جهازك مش متصل بالنت، ومش هقدر أسمعك دلوقتي.\n${widget.isQuiz ? 'ادخل على سند، واختبر نفسك لما النت يرجع.' : 'تقدر تدخل على الورد اللي بعده، وتسمّع لما النت يرجع.'}',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF1F2D27), fontSize: 13, fontWeight: FontWeight.w700, height: 1.6),
              ),
              if (!widget.isQuiz && widget.nav.onNext != null) TextButton(onPressed: widget.nav.onNext, child: const Text('الورد اللي بعده')),
            ]),
          ),
        ],
        if (_progress.done && total > 0) ...[
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E4A),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () => widget.onCompleted(hints: _usedHints),
            icon: const Icon(Icons.check_circle_outline),
            label: Text(
              widget.isQuiz ? 'ما شاء الله! خلصت الاختبار، ادخل على سند' : !widget.nav.isToday && widget.nav.onNext == null ? 'ما شاء الله! خلصت، ارجع لورد اليوم' : 'ما شاء الله! ادخل على الورد اللي بعده',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (!widget.isQuiz) RepeatOneSwitch(value: widget.repeatOne, onChanged: widget.onRepeatOne),
        const SizedBox(height: 10),
        if (!widget.isQuiz) RangePicker(loading: widget.loading, onOpen: (source, {required play}) async {
          await _stopListening();
          await widget.onOpenRange(source, play: play);
        }),
        if (widget.isQuiz && !_progress.done)
          TextButton(onPressed: widget.onLeaveQuiz, child: const Text('مش دلوقتي، ادخل على سند')),
      ],
    );
  }
}
