import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/widget_theme.dart';
import '../services/mushaf.dart';
import '../services/quran_api_service.dart';

/// ما يتغير على الصفحة: مكان الورد، وما ظهر من التسميع، والآية التي تُقرأ.
@immutable
class MushafMarks {
  final Map<int, int> offsets; // ترتيب أول كلمة من كل آية في الورد
  final int? revealed; // null: كل الكلمات ظاهرة
  final Set<int> unsure;
  final int playing;
  const MushafMarks({required this.offsets, this.revealed, this.unsure = const {}, this.playing = 0});

  @override
  bool operator ==(Object other) =>
      other is MushafMarks &&
      identical(other.offsets, offsets) &&
      other.revealed == revealed &&
      other.playing == playing &&
      setEquals(other.unsure, unsure);
  @override
  int get hashCode => Object.hash(revealed, playing, unsure.length);
}

/// مقاسات الصفحة: السطور تملأ العرض، وتقرب من بعضها لو الشاشة قصيرة.
class MushafGeometry {
  static const side = 11.5, head = 29.0, bottom = 9.5;
  final Size size;
  final MushafPage page;
  late final double width = max(1, min(size.width - side * 2, _height / 15 / 0.094));
  late final double line = min(width * 0.128, _height / page.lines.length);
  late final double left = (size.width - width) / 2;
  late final double top = head + (_height - line * page.lines.length) / 2;
  MushafGeometry(this.size, this.page);
  double get _height => max(1, size.height - head - bottom);

  /// أعلى وأسفل السطور التي فيها الورد.
  (double, double)? bounds(Set<int> ayahs) {
    final rows = [for (final (i, l) in page.lines.indexed) if (l.tokens.any((t) => ayahs.contains(t.ayah))) i];
    return rows.isEmpty ? null : (top + rows.first * line, top + (rows.last + 1) * line);
  }
}

class MushafPageView extends StatefulWidget {
  final Mushaf mushaf;
  final MushafPage page;
  final WidgetTheme theme;
  final MushafMarks marks;
  const MushafPageView({super.key, required this.mushaf, required this.page, required this.theme, required this.marks});

  @override
  State<MushafPageView> createState() => _MushafPageViewState();
}

class _MushafPageViewState extends State<MushafPageView> {
  String? _family; // null: لم يصل الخط بعد
  bool _plain = false; // تأخر أو لا يوجد نت: نعرض الصفحة بالخط العادي لحد ما ينزل
  Timer? _timer;
  final _glyphs = _Glyphs();

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 5), _usePlain);
    _fetch();
  }

  void _usePlain() {
    if (mounted && _family == null) setState(() => _plain = true);
  }

  Future<void> _fetch() async {
    try {
      final family = await MushafFonts.instance.family(widget.page.number);
      _timer?.cancel();
      if (mounted) setState(() => _family = family);
    } catch (_) {
      if (!mounted) return;
      _usePlain();
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 20), _fetch); // النت رجع
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _glyphs.clear();
    super.dispose();
  }

  String get _label {
    final m = widget.marks, words = StringBuffer('صفحة ${widget.page.number}. ');
    for (final t in widget.page.lines.expand((l) => l.tokens)) {
      final at = m.offsets[t.ayah];
      if (at != null && (t.isEnd || m.revealed == null || at + t.word < m.revealed!)) words.write('${widget.mushaf.plain(t)} ');
    }
    return words.toString();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: _label,
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _PagePainter(widget.mushaf, widget.page, widget.theme, widget.marks, _family, _plain, _glyphs),
          ),
        ),
      );
}

/// كلمات مرسومة جاهزة، حتى لا نقيسها مع كل تغيير.
class _Glyphs {
  final Map<(String, Color, double, String?), TextPainter> _cache = {};
  TextPainter get(String text, Color color, double size, String? family, {FontWeight weight = FontWeight.w400}) =>
      _cache[(text, color, size, family)] ??= TextPainter(
        text: TextSpan(text: text, style: TextStyle(fontFamily: family, fontSize: size, color: color, fontWeight: weight)),
        textDirection: TextDirection.rtl,
        maxLines: 1,
      )..layout();

  void clear() {
    for (final p in _cache.values) {
      p.dispose();
    }
    _cache.clear();
  }
}

class _PagePainter extends CustomPainter {
  final Mushaf mushaf;
  final MushafPage page;
  final WidgetTheme theme;
  final MushafMarks marks;
  final String? family;
  final bool plain;
  final _Glyphs glyphs;
  const _PagePainter(this.mushaf, this.page, this.theme, this.marks, this.family, this.plain, this.glyphs);

  static const _ink = Color(0xFF1B1B17), _wird = Color(0xFF08784F), _brown = Color(0xFF8A6A2B), _gold = Color(0xFFC5A059);

  /// لون الإطار وشريط أعلى الصفحة لكل شكل ودجت (المقابل: ‎#reader.theme-*‎ في index.html).
  static const _frames = {
    WidgetTheme.classic: (_gold, Color(0xFFFFFDF7)),
    WidgetTheme.emerald: (Color(0xFF1B5E4A), Color(0xFFDDEBE4)),
    WidgetTheme.gold: (Color(0xFF9C7B37), Color(0xFFF2E4C2)),
    WidgetTheme.turquoise: (Color(0xFF0F7C8A), Color(0xFFD3EEEC)),
    WidgetTheme.night: (Color(0xFF2B3A78), Color(0xFFDDE1F3)),
  };

  bool _mine(MushafToken t) => marks.offsets.containsKey(t.ayah);

  /// null: كلمة لم تُسمّع بعد.
  Color? _color(MushafToken t) {
    final at = marks.offsets[t.ayah], shown = marks.revealed;
    if (at == null) return _ink;
    if (shown == null) {
      return marks.playing != 0 && marks.playing != t.ayah ? _wird.withValues(alpha: .55) : _wird;
    }
    if (t.isEnd) return _brown;
    final i = at + t.word;
    if (i >= shown) return null;
    if (marks.unsure.contains(i)) return const Color(0xFFB07700);
    return i == shown - 1 ? _wird : _ink;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final (frame, band) = _frames[theme]!;
    final g = MushafGeometry(size, page);
    final rect = Offset.zero & size, paint = Paint();
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(6)), paint..color = const Color(0xFFFFFDF7));
    paint.style = PaintingStyle.stroke;
    canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(.75), const Radius.circular(5.5)), paint..color = frame..strokeWidth = 1.5);
    canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(4.5), const Radius.circular(3)), paint..color = const Color(0xFFE4D3A6)..strokeWidth = 1);
    paint.style = PaintingStyle.fill;

    void text(TextPainter p, double x, double middle) => p.paint(canvas, Offset(x, middle - p.height / 2));
    final (surah, juz) = mushaf.header(page.number);
    canvas.drawRRect(RRect.fromLTRBR(11.5, 9.5, size.width - 11.5, 27.5, const Radius.circular(4)), paint..color = band);
    final name = glyphs.get(surah, _brown, 12, 'Cairo', weight: FontWeight.w700);
    text(name, size.width - 15.5 - name.width, 18.5);
    text(glyphs.get('الجزء ${QuranApiService.arDigits(juz)}', _brown, 12, 'Cairo', weight: FontWeight.w700), 15.5, 18.5);

    final ready = family != null || plain;
    final font = family ?? 'Amiri', weight = family == null ? FontWeight.w700 : FontWeight.w400;
    String glyph(MushafToken t) => family == null ? mushaf.plain(t) : t.glyph;
    var fontSize = g.width * .985 / page.width;
    if (family == null && plain) {
      var widest = 1.0;
      for (final l in page.lines) {
        widest = max(widest, l.tokens.fold(0.0, (n, t) => n + 4 + glyphs.get(glyph(t), _ink, 20, font, weight: weight).width));
      }
      fontSize = 20 * g.width / widest;
    }

    for (final (i, line) in page.lines.indexed) {
      final y = g.top + i * g.line, middle = y + g.line / 2, center = size.width / 2;
      if (line.surah > 0) {
        final box = RRect.fromLTRBR(g.left, y + 2, g.left + g.width, y + g.line - 2, const Radius.circular(7));
        canvas.drawRRect(box, Paint()..shader = const LinearGradient(colors: [Color(0xFFEBD9AC), Color(0xFFF9F0D8), Color(0xFFEBD9AC)]).createShader(box.outerRect));
        canvas.drawRRect(box, Paint()..color = _gold..style = PaintingStyle.stroke..strokeWidth = 1.5);
        final p = glyphs.get(mushaf.surahName(line.surah), const Color(0xFF1B5E4A), g.width * .054, 'Amiri', weight: FontWeight.w700);
        text(p, center - p.width / 2, middle);
        continue;
      }
      if (line.basmalah) {
        final p = glyphs.get('بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ', _ink, g.width * .054, 'Amiri', weight: FontWeight.w700);
        text(p, center - p.width / 2, middle);
        continue;
      }
      if (!ready) continue;
      final painters = [for (final t in line.tokens) glyphs.get(glyph(t), _color(t) ?? _ink, fontSize, font, weight: weight)];
      final used = painters.fold(0.0, (n, p) => n + p.width), gaps = painters.length - 1;
      final gap = gaps == 0 ? 0.0 : line.centered ? 0.0 : (g.width - used) / gaps;
      var x = line.centered || gaps == 0 ? center + (used + gap * gaps) / 2 : g.left + g.width;
      final at = <double>[]; // يسار كل كلمة
      for (final p in painters) {
        x -= p.width;
        at.add(x);
        x -= gap;
      }
      final mine = [for (var n = 0; n < painters.length; n++) if (_mine(line.tokens[n])) n];
      if (mine.isNotEmpty) {
        final blank = marks.revealed != null;
        final box = RRect.fromLTRBR(at[mine.last] - 3, y + g.line * .03, at[mine.first] + painters[mine.first].width + 3,
            y + g.line * .97, const Radius.circular(8));
        if (blank) canvas.drawRRect(box, paint..color = const Color(0xFFDCC591));
        canvas.drawRRect(
            blank ? RRect.fromLTRBR(box.left, box.top, box.right, box.bottom - 1.5, const Radius.circular(8)) : box,
            paint..color = blank ? const Color(0xFFFBF3DD) : const Color(0x1F08784F));
      }
      for (final (n, p) in painters.indexed) {
        if (_color(line.tokens[n]) != null) text(p, at[n], middle);
      }
    }
  }

  @override
  bool shouldRepaint(_PagePainter old) =>
      old.page != page || old.theme != theme || old.marks != marks || old.family != family || old.plain != plain;
}
