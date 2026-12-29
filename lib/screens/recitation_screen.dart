import 'package:flutter/material.dart';
import '../models/wird_plan.dart';
import '../models/wird_source.dart';
import '../models/widget_theme.dart';
import '../services/audio_service.dart';
import '../services/mic_permission.dart';
import '../services/recitation_listener.dart';
import '../services/recitation_matcher.dart';
import '../services/mushaf.dart';
import '../widgets/mushaf_reader.dart';
import 'range_picker.dart';
import 'wird_navigation.dart';

class RecitationScreen extends StatefulWidget {
  final DailyWird wird;
  final WirdNavigation nav;
  final WidgetTheme theme;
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
    this.theme = WidgetTheme.classic,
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
    if (Mushaf.instance == null) {
      Mushaf.load().then((_) {
        if (mounted) setState(() {});
      }, onError: (_) {}); // الخطأ يظهر في صفحة المصحف نفسها
    }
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
    final before = widget.before, first = widget.wird.globalAyahNumbers.first, mushaf = Mushaf.instance;
    // اللي قبله ظاهر في نفس الصفحة: لا نكرره
    final onPage = before != null && mushaf != null && mushaf.pageOf(first - 1) == mushaf.pageOf(first);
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
      else if (onPage)
        const Text('كمّل المكان الفاضي في الصفحة', textAlign: TextAlign.center, style: TextStyle(color: green, fontWeight: FontWeight.bold))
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

  Widget _banner() {
    final last = !widget.nav.isToday && widget.nav.onNext == null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1B5E4A),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x5C0A281E), blurRadius: 26, offset: Offset(0, 10))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(
          widget.isQuiz ? 'ما شاء الله! خلصت الاختبار' : 'ما شاء الله، حفظته!',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFC5A059),
            foregroundColor: const Color(0xFF14251E),
            minimumSize: const Size(0, 46),
            padding: const EdgeInsets.symmetric(horizontal: 26),
          ),
          onPressed: () => widget.onCompleted(hints: _usedHints),
          child: Text(
            widget.isQuiz ? 'ادخل على سند' : last ? 'خلصت، ارجع لورد اليوم' : 'الورد اللي بعده',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, screen) => ListView(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 16),
      children: [
        if (widget.isQuiz) ...[..._quizHead(), const SizedBox(height: 10)],
        if (!_micAllowed) ...[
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
          const SizedBox(height: 10),
        ],
        if (_offline) ...[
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
          const SizedBox(height: 10),
        ],
        MushafReader(
          height: MushafReader.heightFor(screen, above: widget.isQuiz ? 130 : 0),
          wird: widget.wird,
          nav: widget.nav,
          theme: widget.theme,
          loading: widget.loading,
          isQuiz: widget.isQuiz,
          onTogglePlay: () async {
            await _stopListening();
            widget.onTogglePlay();
          },
          repeatOne: widget.repeatOne,
          onRepeatOne: widget.onRepeatOne,
          reciting: Reciting(
            revealed: _progress.revealed,
            unsure: {..._progress.unsure},
            listening: _listening,
            heard: _progress.pending.isEmpty ? 'سامعك… كمّل' : 'سمعتُ: ${_progress.pending}',
            hintLabel: widget.isQuiz ? 'تلميح' : _hintsLeft > 0 ? 'تلميح\n($_hintsLeft)' : 'إعادة',
            onMic: _toggleListen,
            onHint: _useHint,
            banner: _progress.done && _progress.total > 0 ? _banner() : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 16, 10, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _below()),
        ),
      ],
    ));
  }

  List<Widget> _below() => [
        if (_progress.unsure.isNotEmpty) ...[
          const Text(
            'الكلمات الذهبية المايك ما سمعهاش بوضوح — راجعها بنفسك',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF9C7B37), fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
        ],
        if (!widget.isQuiz) ...[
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
        if (!widget.isQuiz) RepeatOneSwitch(value: widget.repeatOne, onChanged: widget.onRepeatOne),
        const SizedBox(height: 10),
        if (!widget.isQuiz) RangePicker(loading: widget.loading, onOpen: (source, {required play}) async {
          await _stopListening();
          await widget.onOpenRange(source, play: play);
        }),
        if (widget.isQuiz && !_progress.done)
          TextButton(onPressed: widget.onLeaveQuiz, child: const Text('مش دلوقتي، ادخل على سند')),
      ];
}
