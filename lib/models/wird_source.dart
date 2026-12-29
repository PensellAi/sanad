import 'dart:math';
import '../services/quran_api_service.dart';
import 'quran_meta.dart';
import 'wird_plan.dart';

/// سلسلة مواضع (سور أو أجزاء أو نطاقات)، كل موضع يُقسّم إلى أوراد.
abstract class WirdSource {
  const WirdSource();
  int get length;
  Future<List<DailyWird>> load(int pos);
}

/// خطة الحفظ: كل السور أو الأجزاء بالترتيب الذي اختاره المستخدم.
class PlanSource extends WirdSource {
  final StartMode mode;
  const PlanSource(this.mode);

  static int positionOf(WirdPlan plan) => switch (plan.mode) {
        StartMode.shortSurahs => plan.shortOrderIdx % QuranApiService.shortSurahOrder.length,
        StartMode.juz => plan.juzCursor - 1,
        StartMode.surah => plan.currentSurah - 1,
      };

  @override
  int get length => switch (mode) {
        StartMode.shortSurahs => QuranApiService.shortSurahOrder.length,
        StartMode.juz => 30,
        StartMode.surah => 114,
      };

  @override
  Future<List<DailyWird>> load(int pos) => switch (mode) {
        StartMode.shortSurahs => QuranApiService.instance.fetchSurahChunks(QuranApiService.shortSurahOrder[pos]),
        StartMode.juz => QuranApiService.instance.fetchJuzChunks(pos + 1),
        StartMode.surah => QuranApiService.instance.fetchSurahChunks(pos + 1),
      };
}

/// ورد اليوم هو أول ورد لسه ما اتحفظش من مكان العلامة، حتى لو المحفوظ اتسمّع من التقليب أو من جهاز تاني.
/// (المقابل: firstNewWird في index.html). [chunks]: أوراد الموضع الحالي في الخطة.
Future<(WirdPlan, List<DailyWird>)> firstNewWird(WirdPlan plan, List<DailyWird> chunks) async {
  if (chunks.isEmpty) return (plan, chunks);
  final known = plan.memorizedGlobalAyahs.toSet();
  bool isNew(DailyWird w) => w.globalAyahNumbers.isEmpty || !w.globalAyahNumbers.every(known.contains);
  if (isNew(chunks[plan.chunkIdx])) return (plan.withReviewing(false), chunks);
  if (plan.reviewing) return (plan, chunks);
  final source = PlanSource(plan.mode);
  var pos = PlanSource.positionOf(plan), idx = plan.chunkIdx, list = chunks;
  for (var n = 0; n <= source.length; n++) {
    while (idx < list.length && !isNew(list[idx])) {
      idx++;
    }
    if (idx < list.length) {
      return (
        switch (plan.mode) {
          StartMode.shortSurahs => plan.copyWith(shortOrderIdx: pos, currentSurah: QuranApiService.shortSurahOrder[pos], chunkIdx: idx),
          StartMode.juz => plan.copyWith(juzCursor: pos + 1, chunkIdx: idx),
          StartMode.surah => plan.copyWith(currentSurah: pos + 1, chunkIdx: idx),
        },
        list
      );
    }
    pos = (pos + 1) % source.length;
    idx = 0;
    list = await source.load(pos);
  }
  return (plan.withReviewing(true), chunks); // حفظ الخطة كلها: يراجعها بالترتيب
}

/// من الآية [from] إلى الآية [to] (ترتيبها داخل السورة أو الجزء، يبدأ من 1).
class AyahRange {
  final int? surah;
  final int? juz;
  final int from;
  final int to;
  const AyahRange.surah(int this.surah, this.from, this.to) : juz = null;
  const AyahRange.juz(int this.juz, this.from, this.to) : surah = null;
}

/// ما اختاره المستخدم ليسمّعه أو يسمعه، أو كل ما حفظه.
class RangesSource extends WirdSource {
  final List<AyahRange> ranges;
  const RangesSource(this.ranges);

  /// كل مجموعة آيات محفوظة متتالية داخل سورة واحدة.
  factory RangesSource.memorized(List<int> globalAyahs) {
    final sorted = globalAyahs.toSet().toList()..sort();
    final ranges = <AyahRange>[];
    var start = 1, i = 0;
    for (var s = 0; s < surahAyahCounts.length; s++) {
      final end = start + surahAyahCounts[s];
      while (i < sorted.length && sorted[i] < end) {
        final first = sorted[i];
        while (i + 1 < sorted.length && sorted[i + 1] == sorted[i] + 1 && sorted[i + 1] < end) {
          i++;
        }
        ranges.add(AyahRange.surah(s + 1, first - start + 1, sorted[i] - start + 1));
        i++;
      }
      start = end;
    }
    return RangesSource(ranges);
  }

  @override
  int get length => ranges.length;

  @override
  Future<List<DailyWird>> load(int pos) => QuranApiService.instance.fetchRange(ranges[pos]);
}

/// اختبار مفاجئ: ورد أو وردان متتاليان (أو سورة صغيرة كاملة) من المحفوظ.
class QuizSource extends WirdSource {
  final DailyWird wird;
  final DailyWird? before; // آيتان قبل بداية الاختبار، ليعرف من أين يبدأ. null من أول السورة
  const QuizSource(this.wird, [this.before]);

  /// [n]: ترتيب آخر آية قبله في السورة.
  static Future<DailyWird?> _before(int surah, int n) async => n < 1
      ? null
      : (await QuranApiService.instance.fetchRange(AyahRange.surah(surah, max(1, n - 1), n))).reduce((a, b) => a.joined(b));

  /// كل آية محفوظة لها نفس الفرصة. [avoid]: أول آية في الورد المعروض، فلا يتكرر لو فيه غيره.
  static Future<WirdView> pick(List<int> memorized, Random random, {int avoid = 0}) async {
    final ranges = RangesSource.memorized(memorized);
    final total = ranges.ranges.fold(0, (n, r) => n + r.to - r.from + 1);
    late DailyWird wird;
    late AyahRange range;
    var skipped = 0;
    for (var attempt = 0; attempt < 6; attempt++) {
      var ayah = random.nextInt(total);
      var pos = 0;
      while (ayah >= ranges.ranges[pos].to - ranges.ranges[pos].from + 1) {
        ayah -= ranges.ranges[pos].to - ranges.ranges[pos].from + 1;
        pos++;
      }
      range = ranges.ranges[pos];
      final wirds = await ranges.load(pos);
      var i = 0;
      skipped = 0;
      while (ayah >= wirds[i].globalAyahNumbers.length) {
        final n = wirds[i++].globalAyahNumbers.length;
        ayah -= n;
        skipped += n;
      }
      wird = wirds[i];
      if (i + 1 < wirds.length && random.nextBool()) wird = wird.joined(wirds[i + 1]);
      if (wird.globalAyahNumbers.first != avoid) break;
    }
    return WirdView(QuizSource(wird, await _before(range.surah!, range.from - 1 + skipped)), 0, [wird], 0);
  }

  @override
  int get length => 1;

  @override
  Future<List<DailyWird>> load(int pos) async => [wird];
}

/// ورد معيّن داخل سلسلة، ومنه نصل للسابق والتالي.
class WirdView {
  final WirdSource source;
  final int pos;
  final List<DailyWird> chunks;
  final int idx;
  const WirdView(this.source, this.pos, this.chunks, this.idx);

  static Future<WirdView> first(WirdSource source) async => WirdView(source, 0, await source.load(0), 0);

  DailyWird get wird => chunks[idx];
  bool get isPlan => source is PlanSource;
  bool get isQuiz => source is QuizSource;
  bool get hasPrev => idx > 0 || pos > 0;
  bool get hasNext => idx + 1 < chunks.length || pos + 1 < source.length;
  bool samePlace(WirdView other) => isPlan && other.isPlan && pos == other.pos && idx == other.idx;

  /// الورد السابق (-1) أو التالي (1). null عند نهاية السلسلة، إلا مع [wrap] فنبدأ من أولها.
  Future<WirdView?> step(int dir, {bool wrap = false}) async {
    final i = idx + dir;
    if (i >= 0 && i < chunks.length) return WirdView(source, pos, chunks, i);
    var p = pos + dir;
    if (p < 0 || p >= source.length) {
      if (!wrap) return null;
      p %= source.length;
    }
    final next = p == pos ? chunks : await source.load(p);
    return WirdView(source, p, next, dir > 0 ? 0 : next.length - 1);
  }
}
