import 'dart:async';
import 'dart:math';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../models/widget_theme.dart';
import '../models/wird_plan.dart';
import '../screens/wird_navigation.dart';
import '../services/audio_service.dart';
import '../services/error_reporter.dart';
import '../services/mushaf.dart';
import '../services/quran_api_service.dart';
import 'mushaf_page.dart';

/// ما يخص صفحة التسميع: الكلمات مخفية وتظهر كلمة كلمة.
class Reciting {
  final int revealed;
  final Set<int> unsure;
  final bool listening;
  final String heard; // يظهر أعلى الصفحة أثناء السماع
  final String hintLabel;
  final VoidCallback onMic;
  final VoidCallback onHint;
  final Widget? banner; // بعد آخر كلمة
  const Reciting({
    required this.revealed,
    required this.unsure,
    required this.listening,
    required this.heard,
    required this.hintLabel,
    required this.onMic,
    required this.onHint,
    this.banner,
  });
}

/// صفحة المصحف وأزرارها، مشتركة بين الورد والتسميع (المقابل: «صفحة المصحف» في index.html).
class MushafReader extends StatefulWidget {
  final double height;
  final DailyWird wird;
  final WirdNavigation nav;
  final WidgetTheme theme;
  final bool loading;
  final bool isQuiz;
  final VoidCallback onTogglePlay;
  final bool repeatOne;
  final ValueChanged<bool> onRepeatOne;
  final AudioMode? audioMode; // null في التسميع: يشغّل الورد فقط
  final ValueChanged<AudioMode>? onAudioMode;
  final VoidCallback? onMemorized;
  final Reciting? reciting;

  const MushafReader({
    super.key,
    required this.height,
    required this.wird,
    required this.nav,
    required this.onTogglePlay,
    required this.repeatOne,
    required this.onRepeatOne,
    this.theme = WidgetTheme.classic,
    this.loading = false,
    this.isQuiz = false,
    this.audioMode,
    this.onAudioMode,
    this.onMemorized,
    this.reciting,
  });

  /// الصفحة تملأ الشاشة، ويظهر طرف اللي تحتها.
  static double heightFor(BoxConstraints screen, {double above = 0}) =>
      max(470, min(screen.maxHeight - above - 14, screen.maxWidth * 1.92 + 95));

  @override
  State<MushafReader> createState() => _MushafReaderState();
}

const _green = Color(0xFF1B5E4A), _gold = Color(0xFFC5A059), _soft = Color(0xFFE8F2EE);
const _playColor = Color(0xFFF3E3B9), _playText = Color(0xFF4A3710);
const _footHeight = 53.0;

class _MushafReaderState extends State<MushafReader> {
  final _audio = SanadAudioService.instance;
  Mushaf? _mushaf = Mushaf.instance;
  bool _failed = false;
  PageController? _pages;
  int _page = 1;
  int _played = 0; // آخر صفحة وصلها الصوت
  Offset? _dockAt; // مكان اختاره المستخدم بالسحب
  bool _lit = true;
  Timer? _fade, _turn;
  Map<int, int> _offsets = const {}; // ترتيب أول كلمة من كل آية داخل الورد

  @override
  void initState() {
    super.initState();
    _measure();
    _audio.current.addListener(_follow);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    _fadeLater();
    if (_mushaf == null) _load(); else _start();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final mushaf = await Mushaf.load();
      if (!mounted) return;
      setState(() {
        _mushaf = mushaf;
        _start();
      });
    } catch (e) {
      reportError('mushaf file', e);
      if (mounted) setState(() => _failed = true);
    }
  }

  void _start() {
    _page = _target;
    _pages = PageController(initialPage: _page - 1);
    _prepare();
  }

  void _measure() {
    final out = <int, int>{};
    var words = 0, ayah = 0;
    final ids = widget.wird.globalAyahNumbers;
    for (final t in widget.wird.tokens) {
      if (ayah < ids.length) out.putIfAbsent(ids[ayah], () => words);
      t.word == null ? ayah++ : words++;
    }
    _offsets = out;
    _words = words;
  }

  int _words = 0;

  /// أول الورد، أو مكان الكلمة الجاية في التسميع.
  int get _target {
    final ids = widget.wird.globalAyahNumbers, r = widget.reciting;
    if (ids.isEmpty) return 1;
    if (r == null) return _mushaf!.pageOf(ids.first);
    final next = min(r.revealed, max(0, _words - 1));
    final ayah = ids.lastWhere((a) => (_offsets[a] ?? next + 1) <= next, orElse: () => ids.first);
    return _mushaf!.pageOfWord(ayah, next - (_offsets[ayah] ?? 0));
  }

  @override
  void didUpdateWidget(covariant MushafReader old) {
    super.didUpdateWidget(old);
    final a = old.wird.globalAyahNumbers, b = widget.wird.globalAyahNumbers;
    if (a.length != b.length || (a.isNotEmpty && a.first != b.first)) {
      _measure();
      _dockAt = null;
      if (_mushaf != null) _afterBuild(() => _go(_target));
    } else if (widget.reciting != null && widget.reciting!.revealed != old.reciting?.revealed && _mushaf != null) {
      final p = _target; // الكلمة الجاية في الصفحة اللي بعدها
      if (p != _page) {
        _turn?.cancel();
        _turn = Timer(const Duration(milliseconds: 350), () => _go(p));
      }
    }
  }

  void _afterBuild(VoidCallback f) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) f();
      });

  @override
  void dispose() {
    _audio.current.removeListener(_follow);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _fade?.cancel();
    _turn?.cancel();
    _pages?.dispose();
    super.dispose();
  }

  void _go(int page) {
    final pages = _pages;
    if (!mounted || pages == null || !pages.hasClients || page < 1 || page > Mushaf.pageCount) return;
    if ((page - _page).abs() < 3 && !MediaQuery.disableAnimationsOf(context)) {
      pages.animateToPage(page - 1, duration: const Duration(milliseconds: 320), curve: Curves.easeInOut);
    } else {
      pages.jumpToPage(page - 1);
    }
  }

  void _onPage(int index) {
    setState(() => _page = index + 1);
    _prepare();
  }

  void _prepare() {
    for (final p in [_page, _page + 1, _page - 1, _page + 2]) {
      if (p >= 1 && p <= Mushaf.pageCount) MushafFonts.instance.family(p).ignore();
    }
  }

  /// الصوت وصل لآية في صفحة تانية: نقلب معاه، إلا لو المستخدم بيتفرج على صفحة غيرها.
  void _follow() {
    final ayah = _audio.current.value;
    if (ayah == 0 || widget.reciting != null || _mushaf == null) return;
    final p = _mushaf!.pageOf(ayah), first = ayah == widget.wird.globalAyahNumbers.first;
    if (p != _page && (first || _page == _played)) _afterBuild(() => _go(p));
    _played = p;
  }

  // ===== الأزرار الخفيفة: تظهر مع أي لمسة، وتخف بعد ٣ ثواني =====
  void _onPointer(PointerEvent e) {
    if (e is PointerDownEvent) {
      _fade?.cancel();
      if (!_lit) setState(() => _lit = true);
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      _fadeLater();
    }
  }

  void _fadeLater() {
    _fade?.cancel();
    _fade = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _lit = false);
    });
  }

  bool get _hasWird => _mushaf!.page(_page).lines.any((l) => l.tokens.any((t) => _offsets.containsKey(t.ayah)));

  void _back() {
    if (!_hasWird) {
      _go(_target);
    } else {
      widget.nav.onToday();
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SizedBox(
          height: widget.height,
          child: Column(children: [
            Expanded(child: _mushaf == null ? _waiting() : LayoutBuilder(builder: (_, box) => _reader(box.biggest))),
            SizedBox(height: _footHeight, child: Padding(padding: const EdgeInsets.only(top: 7), child: _foot())),
          ]),
        ),
      );

  Widget _waiting() => Container(
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFFFFDF7),
          border: Border.all(color: _gold, width: 1.5),
          borderRadius: BorderRadius.circular(6),
        ),
        child: !_failed
            ? const SizedBox.shrink()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('تعذّر فتح صفحات المصحف. جرّب تاني.', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                FilledButton(onPressed: _load, child: const Text('إعادة المحاولة')),
              ]),
      );

  Widget _reader(Size size) {
    final r = widget.reciting, banner = r?.banner, mushaf = _mushaf!;
    final wird = _hasWird ? MushafGeometry(size, mushaf.page(_page)).bounds(_offsets.keys.toSet()) : null;
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
        child: ListenableBuilder(
          listenable: Listenable.merge([_audio.current, _audio.isPlaying]),
          builder: (_, __) => PageView.builder(
            controller: _pages,
            itemCount: Mushaf.pageCount,
            onPageChanged: _onPage,
            itemBuilder: (_, i) => MushafPageView(
              key: ValueKey(i),
              mushaf: mushaf,
              page: mushaf.page(i + 1),
              theme: widget.theme,
              marks: MushafMarks(
                offsets: _offsets,
                revealed: r?.revealed,
                unsure: r == null ? const {} : {...r.unsure},
                playing: r == null && _audio.isPlaying.value ? _audio.current.value : 0,
              ),
            ),
          ),
        ),
      ),
      if (widget.loading)
        const Positioned(top: 0, left: 6, right: 6, child: LinearProgressIndicator(color: _green, backgroundColor: _soft)),
      if (r != null && r.listening)
        Positioned(
          top: 9,
          left: 12,
          right: 12,
          child: IgnorePointer(
            child: Container(
              height: 19,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(4)),
              child: Text(r.heard,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(color: _green, fontSize: 12, height: 1.2, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      if (banner != null) ...[
        if (wird != null)
          Positioned.fill(
            child: CustomSingleChildLayout(delegate: _Beside(wird, minTop: 8, stretch: true), child: banner),
          ),
      ] else
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _Beside(wird ?? (200, 200), minTop: 32, at: _dockAt),
            child: _dock(size),
          ),
        ),
    ]);
  }

  // ===== الأزرار على الشمال، وتتحرك بالسحب =====
  final _dockKey = GlobalKey();

  void _drag(DragUpdateDetails d, Size size) {
    final dock = _dockKey.currentContext?.findRenderObject() as RenderBox?;
    final reader = dock?.parent as RenderBox?;
    if (dock == null || reader == null) return;
    final box = dock.size, now = _dockAt ?? dock.localToGlobal(Offset.zero, ancestor: reader);
    final to = now + d.globalPosition - _finger;
    _finger = d.globalPosition;
    setState(() => _dockAt = Offset(
          to.dx.clamp(0, max(0, size.width - box.width)),
          to.dy.clamp(0, max(0, size.height - box.height)),
        ));
  }

  Offset _finger = Offset.zero;
  void _grab(DragStartDetails d) => _finger = d.globalPosition;

  Widget _dock(Size size) {
    final r = widget.reciting, listening = r?.listening ?? false;
    void move(DragUpdateDetails d) => _drag(d, size);
    return GestureDetector(
      key: _dockKey,
      dragStartBehavior: DragStartBehavior.down,
      onVerticalDragStart: _grab,
      onVerticalDragUpdate: move,
      onHorizontalDragStart: _grab,
      onHorizontalDragUpdate: move,
      child: AnimatedOpacity(
        duration: Duration(milliseconds: _lit ? 120 : 600),
        opacity: listening ? (_lit ? 1 : .5) : _lit ? 1 : .2,
        alwaysIncludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: const Color(0xF5FFFDF7),
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: const Color(0xFFDCC591)),
            boxShadow: const [BoxShadow(color: Color(0x33142A20), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
            if (r == null)
              _round(icon: Icons.check, label: 'حفظته', color: _green, ink: Colors.white, onTap: widget.onMemorized)
            else ...[
              Text('${_ar(r.revealed)} من ${_ar(_words)}',
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(fontSize: 12, height: 1.3, fontWeight: FontWeight.w700, color: Color(0xFF8A6A2B))),
              _round(
                icon: Icons.mic,
                tooltip: listening ? 'وقف التسميع' : 'ابدأ التسميع',
                color: listening ? const Color(0xFFB3392B) : _green,
                ink: Colors.white,
                onTap: r.onMic,
              ),
            ],
            if (!widget.isQuiz && !listening)
              ValueListenableBuilder<bool>(
                valueListenable: _audio.isPlaying,
                builder: (_, playing, __) => _round(
                  icon: playing ? Icons.stop : Icons.play_arrow,
                  label: playing ? 'إيقاف' : 'تشغيل',
                  color: _playColor,
                  ink: _playText,
                  onTap: widget.onTogglePlay,
                ),
              ),
            if (r != null && !listening) _round(label: r.hintLabel, color: _soft, ink: _green, onTap: r.onHint),
          ]),
        ),
      ),
    );
  }

  Widget _round({IconData? icon, String? label, String? tooltip, required Color color, required Color ink, VoidCallback? onTap}) {
    final button = Material(
      color: color,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(
          dimension: 54,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) Icon(icon, size: label == null ? 28 : 22, color: ink),
            if (label != null)
              Text(label,
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: 11, height: 1.25, fontWeight: FontWeight.w700, color: ink)),
          ]),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }

  // ===== الشريط الثابت تحت الصفحة =====
  Widget _foot() {
    final here = _mushaf == null || _hasWird, other = !widget.nav.isToday && !widget.isQuiz;
    Widget pill(String text, Color color, Color ink, VoidCallback? onTap, {IconData? icon}) => FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: color,
            foregroundColor: ink,
            disabledBackgroundColor: color,
            minimumSize: const Size(0, 46),
            maximumSize: const Size(double.infinity, 46),
            padding: const EdgeInsets.symmetric(horizontal: 13),
          ),
          onPressed: onTap,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 3)],
            Text(text, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          ]),
        );
    Widget arrow(IconData icon, String tip, int page) => Visibility.maintain(
          visible: _mushaf != null && page >= 1 && page <= Mushaf.pageCount,
          child: IconButton(
            style: IconButton.styleFrom(backgroundColor: _soft, foregroundColor: _green, fixedSize: const Size(40, 46)),
            tooltip: tip,
            onPressed: () => _go(page),
            icon: Icon(icon),
          ),
        );
    return LayoutBuilder(
      builder: (_, box) => FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
              arrow(Icons.chevron_left, 'الصفحة السابقة', _page - 1),
              if (here && !other)
                Text('صفحة ${_ar(_page)}',
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF8A6A2B)))
              else
                pill(here ? 'ورد اليوم' : 'ارجع للورد', _gold, const Color(0xFF1F2D27), _back),
              arrow(Icons.chevron_right, 'الصفحة التالية', _page + 1),
            ]),
            const SizedBox(width: 6),
            if (!widget.isQuiz)
              Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
                if (widget.reciting == null) pill('حفظته', _green, Colors.white, widget.onMemorized),
                ValueListenableBuilder<bool>(
                  valueListenable: _audio.isPlaying,
                  builder: (_, playing, __) => pill(playing ? 'إيقاف' : 'تشغيل', _playColor, _playText, widget.onTogglePlay,
                      icon: playing ? Icons.stop : Icons.play_arrow),
                ),
                IconButton(
                  style: IconButton.styleFrom(backgroundColor: _soft, foregroundColor: _green, fixedSize: const Size(42, 46)),
                  tooltip: 'إعدادات التشغيل',
                  onPressed: _settings,
                  icon: const Icon(Icons.repeat),
                ),
              ]),
          ]),
        ),
      ),
    );
  }

  Future<void> _settings() {
    var repeat = widget.repeatOne;
    var mode = widget.audioMode;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFFFFDF7),
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(builder: (context, set) {
          void pick(AudioMode? v) {
            set(() => mode = v);
            widget.onAudioMode?.call(v!);
          }

          void go(VoidCallback? f) {
            Navigator.pop(context);
            f?.call();
          }

          const bold = TextStyle(fontWeight: FontWeight.bold, fontSize: 15);
          const muted = TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF5F7069));
          final nav = widget.nav;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('إعدادات التشغيل', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _green)),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('كرّر نفس الورد', style: bold),
                  value: repeat,
                  onChanged: (v) {
                    set(() => repeat = v!);
                    widget.onRepeatOne(v!);
                  },
                ),
                if (mode == null)
                  const Text('في التسميع بيشغّل الورد بس.', style: muted)
                else ...[
                  const Text('زرار التشغيل يشغّل إيه؟', style: muted),
                  for (final (value, label) in const [
                    (AudioMode.repeatWird, 'الورد المعروض، ويكمّل على اللي بعده'),
                    (AudioMode.playMemorized, 'كل اللي حفظته'),
                  ])
                    RadioListTile<AudioMode>(
                      contentPadding: EdgeInsets.zero,
                      value: value,
                      groupValue: mode,
                      onChanged: pick,
                      title: Text(label, style: bold),
                    ),
                ],
                const Divider(color: Color(0xFFEADDBF), height: 24),
                Text(nav.place.isEmpty ? nav.label : '${nav.label} · ${nav.place}',
                    textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, color: _green)),
                const SizedBox(height: 8),
                Row(children: [
                  for (final (text, f) in [('الورد السابق', nav.onPrev), ('الورد التالي', nav.onNext)])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FilledButton.tonal(onPressed: f == null ? null : () => go(f), child: Text(text)),
                      ),
                    ),
                ]),
                const SizedBox(height: 8),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _green, padding: const EdgeInsets.symmetric(vertical: 12)),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('تمام', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ]),
            ),
          );
        }),
      ),
    );
  }

  static String _ar(int n) => QuranApiService.arDigits(n);
}

/// يضع العنصر جنب الورد من غير ما يغطيه، أو في مكان اختاره المستخدم.
class _Beside extends SingleChildLayoutDelegate {
  final (double, double) wird;
  final double minTop;
  final bool stretch;
  final Offset? at;
  const _Beside(this.wird, {required this.minTop, this.stretch = false, this.at});

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) =>
      stretch ? BoxConstraints.tightFor(width: c.maxWidth - 28).copyWith(maxHeight: c.maxHeight) : c.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final h = child.height, last = max(minTop, size.height - h - 4);
    if (at != null) return Offset(min(at!.dx, max(0, size.width - child.width)), min(at!.dy, last));
    final (a, b) = wird;
    final below = b + 10 + h <= size.height, above = a - 10 - h >= minTop;
    final top = (a + b) / 2 < size.height / 2
        ? (below || !above ? b + 10 : a - 10 - h)
        : (above || !below ? a - 10 - h : b + 10);
    return Offset(stretch ? 14 : 4, top.clamp(minTop, last));
  }

  @override
  bool shouldRelayout(_Beside old) => old.wird != wird || old.at != at || old.minTop != minTop;
}
