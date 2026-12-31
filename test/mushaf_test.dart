import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/models/quran_meta.dart';
import 'package:sanad/models/wird_plan.dart';
import 'package:sanad/models/wird_source.dart';
import 'package:sanad/models/wird_split.dart';
import 'package:sanad/screens/insights_screen.dart';
import 'package:sanad/screens/recitation_screen.dart';
import 'package:sanad/screens/wird_navigation.dart';
import 'package:sanad/services/audio_service.dart';
import 'package:sanad/services/mushaf.dart';
import 'package:sanad/services/quran_api_service.dart';
import 'package:sanad/services/recitation_listener.dart';
import 'package:sanad/widgets/mushaf_page.dart';
import 'package:sanad/widgets/mushaf_reader.dart';

Future<Uint8List> _bundled(int page) => File('assets/mushaf/p$page.ttf').readAsBytes();

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('كل كلمة في صفحات المصحف هي نفس كلمة التطبيق، بالترتيب', () async {
    final mushaf = await Mushaf.load(), ayahs = await QuranApiService.instance.allAyahs();
    var expected = 1, word = 0, words = 0, headers = 0, basmalas = 0;
    for (var p = 1; p <= Mushaf.pageCount; p++) {
      final page = mushaf.page(p);
      expect(page.lines.length, p < 3 ? 8 : 15, reason: 'page $p');
      for (final line in page.lines) {
        if (line.surah > 0) {
          expect([line.surah, word], [++headers, 0]);
          expect(ayahs[expected - 1]['surah']['number'], line.surah);
        }
        if (line.basmalah) basmalas++;
        for (final t in line.tokens) {
          expect(t.ayah, expected, reason: 'page $p');
          if (t.isEnd) {
            expect(word, QuranApiService.instance.wordsOf(ayahs[expected - 1]).length, reason: 'ayah $expected');
            expected++;
            word = 0;
          } else {
            expect(t.word, word);
            if (word == 0) expect([mushaf.pageOf(t.ayah), ayahs[t.ayah - 1]['page']], [p, p]);
            expect(mushaf.pageOfWord(t.ayah, word), p);
            word++;
            words++;
          }
        }
      }
    }
    expect([expected, headers, basmalas, words > 77000], [6237, 114, 112, true]); // الفاتحة بسملتها آية، والتوبة بدون
  });

  test('كل ورد من سورة واحدة وصفحة واحدة، وآياته كاملة، وطوله من سطرين لأربعة', () async {
    final api = QuranApiService.instance, all = await api.allAyahs(), mushaf = await Mushaf.load();
    double lines(DailyWird w) => mushaf.linesOf(w.globalAyahNumbers);
    final bySurah = [for (var s = 1; s <= 114; s++) ...await api.fetchSurahChunks(s)];
    final byJuz = [for (var j = 1; j <= 30; j++) ...await api.fetchJuzChunks(j)];
    List<String> keys(List<DailyWird> l) => [for (final w in l) w.globalAyahNumbers.join(',')];
    expect(keys(byJuz), keys(bySurah)); // نفس الأوراد بأي طريقة حفظ
    expect([for (final w in bySurah) ...w.globalAyahNumbers], [for (var a = 1; a <= 6236; a++) a]);
    var good = 0;
    (int, int) place(int a) => (all[a - 1]['page'] as int, all[a - 1]['surah']['number'] as int);
    for (final w in bySurah) {
      final ids = w.globalAyahNumbers, size = lines(w), here = place(ids.first);
      expect({for (final a in ids) place(a)}, {here});
      expect(w.pageNumber, here.$1);
      if (size > 1.999 && size < 4.001) { good++; continue; }
      // خارج الحدود فقط لو ضم الآية المجاورة أو فصلها لا يصلح
      if (size < 2) {
        for (final a in [ids.first - 1, ids.last + 1]) {
          if (a < 1 || a > 6236 || place(a) != here || all[a - 1]['juz'] != all[ids.first - 1]['juz']) continue;
          final next = bySurah.firstWhere((x) => x.globalAyahNumbers.contains(a));
          expect(size + lines(next), greaterThan(4), reason: '$ids');
        }
      }
    }
    expect([bySurah.length, good / bySurah.length > .87], [2841, true]);
    expect([for (final s in [112, 113, 114, 108]) (await api.fetchSurahChunks(s)).length], [1, 1, 1, 1]);
    expect(wirdStarts.length, 2841);
  });

  test('التقسيم اتغير: يكمّل من أول آية لسه ما اتحفظتش، مش من رقم الورد القديم', () async {
    final chunks = await QuranApiService.instance.fetchSurahChunks(2);
    final known = [for (var a = 8; a < 8 + 40; a++) a]; // أول ٤٠ آية من البقرة، ورقم الورد القديم أبعد
    final plan = WirdPlan(mode: StartMode.surah, startSurah: 2, currentSurah: 2, chunkIdx: 60, memorizedGlobalAyahs: known);
    final (at, _) = await firstNewWird(plan, chunks);
    expect(chunks[at.chunkIdx].globalAyahNumbers, contains(48));
  });

  test('كل صفحة لها خط كامل', () async {
    for (var p = 1; p <= Mushaf.pageCount; p++) {
      expect(MushafFonts.complete(await _bundled(p)), isTrue, reason: 'p$p');
    }
    expect(MushafFonts.complete((await _bundled(5)).sublist(0, 20000)), isFalse);
    expect(MushafFonts.complete(Uint8List(0)), isFalse);
  });

  test('خطوط الصفحات تنزل مرة واحدة، وتشتغل بعدها من غير نت', () async {
    final dir = Directory.systemTemp.createTempSync('sanad_mushaf');
    addTearDown(() => dir.deleteSync(recursive: true));
    var online = false;
    final asked = <int>[];
    MushafFonts make() => MushafFonts(directory: dir, fetch: (p) async {
          asked.add(p);
          if (!online) throw const SocketException('offline');
          return _bundled(p);
        });
    final fonts = make();
    await fonts.init();
    await expectLater(fonts.family(50), throwsA(isA<SocketException>()));
    online = true;
    expect(await fonts.family(50), 'mushaf50'); // النت رجع
    await fonts.keepReady([1, 8]); // الفاتحة وأول البقرة
    online = false;
    asked.clear();
    final reopened = make();
    await reopened.init();
    expect([await reopened.family(50), await reopened.family(1), await reopened.family(2), asked], ['mushaf50', 'mushaf1', 'mushaf2', <int>[]]);
    File('${dir.path}/p1.ttf').writeAsBytesSync([1, 2, 3]); // ملف تالف: ينزل تاني
    online = true;
    final again = make();
    await again.init();
    await again.family(1);
    expect(asked, [1]);
  });

  testWidgets('تقاريري: كل رقم من الآيات المحفوظة نفسها', (t) async {
    expect(jsonDecode(File('assets/quran/quran-v1.json').readAsStringSync())['juz'], juzStartAyahs);
    List<int> r(int a, int b) => [for (var i = a; i <= b; i++) i];
    final mushaf = Mushaf.instance!;
    // من الناس لحد عبس، ومعاهم ٥ آيات من البقرة: ٤٨٣ آية، ولا جزء كامل
    final mine = [...r(8, 12), ...r(5759, 6236)];
    expect([countCompletedJuz(mine), countCompletedSurahs(mine)], [0, 35]);
    expect([countCompletedJuz(r(5673, 6236)), countCompletedJuz(r(5674, 6236)), countCompletedJuz(r(1, 6236))], [1, 0, 30]);
    void same((int, double) a, int lines, double percent) => expect([a.$1, a.$2], [lines, closeTo(percent, 1e-6)]);
    same(mushaf.memorized(mine), 237, 2.6870748); // نفس نتيجة memorizedReport في index.html
    same(mushaf.memorized(r(1, 6236)), 8820, 100);
    same(mushaf.memorized([]), 0, 0);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: InsightsScreen(
          memorized: mine, streakDays: 0, monthAyahs: 600, sharesCount: 0, weekWirds: List.filled(7, 0),
          monthPoints: 0, totalPoints: 0, pointsNote: '', refCode: '',
        ),
      ),
    ));
    await t.pumpAndSettle();
    String tile(String label) => t.widget<Text>(find.descendant(of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first, matching: find.byType(Text)).at(1)).data!;
    expect([for (final l in ['الآيات المحفوظة', 'السور المكتملة', 'الأجزاء المكتملة', 'الأسطر المحفوظة']) tile(l)], ['483', '35', '0', '237']);
    expect(find.text('2.68٪'), findsOneWidget);
  });

  group('صفحة المصحف', () {
    late DailyWird wird;
    var played = 0, memorized = 0, today = 0;
    AudioMode? picked;

    Future<void> show(WidgetTester t, {Reciting? reciting, bool isToday = true, DailyWird? of}) async {
      MushafFonts.instance = MushafFonts(fetch: _bundled);
      await t.runAsync(() async {
        await Mushaf.load();
        wird = of ?? (await QuranApiService.instance.fetchSurahChunks(17))[3];
      });
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MushafReader(
            height: 560,
            wird: wird,
            nav: WirdNavigation(label: 'ورد اليوم', place: '', isToday: isToday, onPrev: null, onNext: null, onToday: () => today++),
            onTogglePlay: () => played++,
            onPlayMode: (v) => picked = v,
            onMemorized: () => memorized++,
            reciting: reciting,
          ),
        ),
      ));
      for (var i = 0; i < 4; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    // خطوط الصفحات بتوصل أثناء الاختبار، وFlutter يعيد الرسم بعدها
    void testPage(String name, Future<void> Function(WidgetTester) body) => testWidgets(name, (t) async {
          await body(t);
          await t.runAsync(() => Future.delayed(const Duration(milliseconds: 150)));
          await t.pumpAndSettle();
        });

    int page(WidgetTester t) => (t.widget<PageView>(find.byType(PageView)).controller!.page! + 1).round();
    String spoken(WidgetTester t) => t.widget<Semantics>(find.descendant(of: find.byType(MushafPageView), matching: find.byType(Semantics)).first).properties.label!;
    double dock(WidgetTester t) => t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;

    testPage('يفتح على صفحة الورد، والتقليب والرجوع', (t) async {
      await show(t);
      final home = page(t);
      expect(home, wird.pageNumber);
      for (final w in wird.allWords) {
        expect(spoken(t), contains(w));
      }
      expect(find.text('ارجع للورد'), findsNothing);
      await t.tap(find.byTooltip('الصفحة التالية'));
      await t.pumpAndSettle();
      expect([page(t), find.text('ارجع للورد').evaluate().length], [home + 1, 1]);
      await t.fling(find.byType(PageView), const Offset(300, 0), 1200); // من اليمين للشمال زي المصحف: التالية
      await t.pumpAndSettle();
      expect(page(t), home + 2);
      await t.tap(find.text('ارجع للورد'));
      await t.pumpAndSettle();
      expect([page(t), today], [home, 0]);
      await show(t, isToday: false);
      await t.tap(find.text('ورد اليوم'));
      expect(today, 1);
    });

    testPage('الأزرار خفيفة، تظهر مع اللمس وتخف بعد ٣ ثواني، وتتسحب', (t) async {
      await show(t);
      await t.pump(const Duration(seconds: 4));
      expect(dock(t), .2);
      final finger = await t.startGesture(const Offset(400, 300));
      await t.pump(const Duration(seconds: 5));
      expect(dock(t), 1);
      await finger.up();
      await t.pump(const Duration(seconds: 2));
      expect(dock(t), 1);
      await t.pump(const Duration(seconds: 2));
      expect(dock(t), .2);
      played = memorized = 0;
      for (final text in ['تشغيل', 'حفظته']) { // على الجنب، ومن تحت
        await t.tap(find.text(text).first);
        await t.tap(find.text(text).last);
      }
      expect([played, memorized], [2, 2]);
      final from = t.getTopLeft(find.byType(AnimatedOpacity)), at = page(t);
      expect(from.dx, lessThan(10));
      await t.drag(find.byIcon(Icons.check), const Offset(200, 0));
      await t.pumpAndSettle();
      expect([t.getTopLeft(find.byType(AnimatedOpacity)).dx > from.dx + 150, page(t)], [true, at]);
      final mid = t.getTopLeft(find.byType(AnimatedOpacity));
      await t.drag(find.byIcon(Icons.check), Offset(0, mid.dy > 200 ? -100 : 100));
      await t.pumpAndSettle();
      expect((t.getTopLeft(find.byType(AnimatedOpacity)).dy - mid.dy).abs(), greaterThan(60));
    });

    testPage('إعدادات التشغيل: اختيار واحد من تلاتة', (t) async {
      await show(t);
      await t.tap(find.byTooltip('إعدادات التشغيل'));
      await t.pumpAndSettle();
      for (final (text, mode) in [('كرّر نفس الورد', AudioMode.repeatOne), ('كل اللي حفظته', AudioMode.playMemorized), ('الورد المعروض، ويكمّل على اللي بعده', AudioMode.repeatWird)]) {
        await t.tap(find.text(text));
        await t.pumpAndSettle();
        final chosen = t.widgetList<RadioListTile<AudioMode>>(find.byType(RadioListTile<AudioMode>)).where((r) => r.value == r.groupValue);
        expect([picked, chosen.single.value], [mode, mode]);
      }
      await t.tap(find.text('تمام'));
      await t.pumpAndSettle();
      expect(find.text('إعدادات التشغيل'), findsNothing);
    });

    Reciting reciting(int n, {bool listening = false}) => Reciting(
        revealed: n, unsure: const {}, listening: listening, heard: 'سامعك… كمّل', hintLabel: 'تلميح', onMic: () {}, onHint: () {});

    testPage('التسميع: كلمات الورد مخفية وتظهر واحدة واحدة، والتلميح يفضل مع المايك', (t) async {
      await show(t, reciting: reciting(0));
      final first = wird.allWords.take(4).join(' ');
      expect([spoken(t).contains(first), find.text('حفظته').evaluate().length, find.text('تشغيل').evaluate().length, find.byTooltip('إعدادات التشغيل').evaluate().length], [false, 0, 0, 0]);
      await show(t, reciting: reciting(4));
      expect([spoken(t).contains(first), spoken(t).contains(wird.allWords[4])], [true, false]);
      await show(t, reciting: reciting(4, listening: true));
      await t.pump(const Duration(seconds: 4));
      expect([dock(t), find.text('تلميح').evaluate().length, find.byIcon(Icons.mic).evaluate().length, find.text('سامعك… كمّل').evaluate().length], [.5, 1, 1, 1]);
    });

    testPage('الصفحة تتقلب مع الصوت، ومع الكلمة الجاية في التسميع', (t) async {
      final mushaf = (await t.runAsync(Mushaf.load))!;
      final chunks = (await t.runAsync(() => QuranApiService.instance.fetchSurahChunks(2)))!;
      final i = List.generate(chunks.length - 1, (i) => i).firstWhere((i) => chunks[i].pageNumber != chunks[i + 1].pageNumber);
      final two = chunks[i].joined(chunks[i + 1]); // زي اختبار على صفحتين
      expect(mushaf.pageOf(two.globalAyahNumbers.last), two.pageNumber + 1);
      addTearDown(() => SanadAudioService.instance.current.value = 0);
      await show(t, of: two);
      final from = page(t), ids = wird.globalAyahNumbers;
      for (final a in ids) {
        SanadAudioService.instance.current.value = a;
        await t.pumpAndSettle();
      }
      expect(page(t), from + 1);
      await show(t, of: two, reciting: reciting(0));
      await t.pumpAndSettle();
      expect(page(t), from);
      await show(t, of: two, reciting: reciting(wird.allWords.length - 1));
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(page(t), from + 1);
    });

    testPage('ورد جديد وصل قبل ما الصفحة تتقلب: يفتح على صفحته هو', (t) async {
      final chunks = (await t.runAsync(() => QuranApiService.instance.fetchSurahChunks(2)))!;
      final i = List.generate(chunks.length - 1, (i) => i).firstWhere((i) => chunks[i].pageNumber != chunks[i + 1].pageNumber);
      final two = chunks[i].joined(chunks[i + 1]);
      await show(t, of: two, reciting: reciting(0));
      Widget reader(DailyWird w, int n) => MaterialApp(home: Scaffold(body: MushafReader(height: 560, wird: w,
          nav: WirdNavigation(label: '', place: '', isToday: true, onPrev: null, onNext: null, onToday: () {}), reciting: reciting(n))));
      await t.pumpWidget(reader(two, two.allWords.length - 1)); // التقليب بعد لحظة
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpWidget(reader(chunks[i], 0));
      for (var n = 0; n < 6; n++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(page(t), chunks[i].pageNumber);
      expect(find.text('ارجع للورد'), findsNothing);
    });

    testPage('آخر المصحف على شاشة عرضها بالكسور، والمساحة تتغير في نص التقليبة: الورد وصفحته واحد', (t) async {
      t.view.devicePixelRatio = 2.625;
      addTearDown(t.view.reset);
      final last = (await t.runAsync(() => QuranApiService.instance.fetchSurahChunks(114)))!.first;
      Widget reader(double w, double h) => MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: w, child: MushafReader(height: h, wird: last,
          nav: WirdNavigation(label: '', place: '', isToday: true, onPrev: null, onNext: null, onToday: () {})))))); 
      for (final w in [370.4, 351.43, 379.49]) {
        await t.pumpWidget(reader(w, 560));
        await _settle(t);
        expect(page(t), 604);
        expect(find.text('ارجع للورد'), findsNothing);
        await t.tap(find.byTooltip('الصفحة السابقة'));
        await t.pump(const Duration(milliseconds: 100));
        await t.pumpWidget(reader(w, 500));
        await t.pumpAndSettle();
        expect(page(t), 603);
        await t.tap(find.text('ارجع للورد'));
        await t.pump(const Duration(milliseconds: 100));
        await t.pumpWidget(reader(w - 1.3, 560));
        await t.pumpAndSettle();
        expect(page(t), 604);
        expect(find.text('ارجع للورد'), findsNothing);
      }
    });

    testPage('النت فاصل: الرسالة على الصفحة، وتختفي مع وقف المايك أو رجوع النت', (t) async {
    const speech = 'plugin.csdcorp.com/speech_to_text';
    final m = t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel(speech), (c) async => true);
    RecitationListener.testOnline = () async => false;
    addTearDown(() => RecitationListener.testOnline = null);
    Future<void> networkError() async {
      await m.handlePlatformMessage(speech, const StandardMethodCodec().encodeMethodCall(
          const MethodCall('notifyError', '{"errorMsg":"error_network","permanent":true}')), (_) {});
      await _settle(t);
    }

    Future<void> listen() async {
      await t.tap(find.byTooltip('ابدأ التسميع'));
      await _settle(t);
      expect(find.byTooltip('وقف التسميع'), findsOneWidget);
      await networkError(); // نجرب التعرف الموجود على الموبايل
      await networkError();
      expect(find.text('النت فاصل، ومش قادر أسمعك'), findsOneWidget);
    }

    await show(t);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: RecitationScreen(
        wird: wird, loading: false, nav: WirdNavigation(label: '', place: '', isToday: true, onPrev: null, onNext: null, onToday: () {}), onQuiz: () async {}, onOpenRange: (_, {required play}) async {}, onCompleted: ({hints = 0}) async {}))));
    await _settle(t);
    await listen();
    await t.tap(find.text('وقف المايك'));
    await _settle(t);
    expect([find.text('النت فاصل، ومش قادر أسمعك').evaluate().length, find.byTooltip('ابدأ التسميع').evaluate().length], [0, 1]);
    await listen();
    RecitationListener.testOnline = () async => true; // النت رجع
    await t.pump(const Duration(seconds: 4));
    await _settle(t);
    expect([find.text('النت فاصل، ومش قادر أسمعك').evaluate().length, find.byTooltip('وقف التسميع').evaluate().length], [0, 1]);
    await t.tap(find.byTooltip('وقف التسميع'));
    await _settle(t);
  });

    testPage('خط لم ينزل: الصفحة تظهر بالخط العادي', (t) async {
      await show(t);
      MushafFonts.instance = MushafFonts(fetch: (_) async => throw const SocketException('offline'));
      await t.tap(find.byTooltip('الصفحة التالية'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(MushafPageView), findsOneWidget);
    });
  });
}
