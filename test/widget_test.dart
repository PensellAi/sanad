import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanad/main.dart';
import 'package:sanad/models/cloud_progress.dart';
import 'package:sanad/models/quran_meta.dart';
import 'package:sanad/models/widget_theme.dart';
import 'package:sanad/models/wird_plan.dart';
import 'package:sanad/screens/home_screen.dart';
import 'package:sanad/screens/load_error_view.dart';
import 'package:sanad/screens/recitation_screen.dart';
import 'package:sanad/screens/settings_screen.dart';
import 'package:sanad/services/sync_service.dart';

// سور وهمية: كل سورة 6 آيات × 10 كلمات = 3 أوراد
Map<String, Object> _seed(WirdPlan plan, List<int> surahs) => {
      'sanad_wird_plan_v2': jsonEncode(plan.toMap()),
      for (final s in surahs)
        'sanad_raw_surah_v3_$s': jsonEncode({
          'data': {
            'number': s,
            'name': 'سورة $s',
            'ayahs': [
              for (var a = 1; a <= 6; a++)
                {'number': s * 100 + a, 'numberInSurah': a, 'text': List.filled(10, 'كلمة').join(' ')},
            ],
          },
        }),
    };

const _channel = MethodChannel('home_widget');
final _saved = <String, Object?>{};
String? _appGroup;

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _boot(WidgetTester t, WirdPlan plan, List<int> surahs, {bool widgetFails = false}) async {
  t.view.physicalSize = const Size(1200, 5000);
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues(_seed(plan, surahs));
  _saved.clear();
  _appGroup = null;
  final m = t.binding.defaultBinaryMessenger;
  m.setMockMethodCallHandler(const MethodChannel('home_widget/updates'), (_) async => null);
  m.setMockMethodCallHandler(_channel, (c) async {
    if (c.method == 'setAppGroupId') _appGroup = (c.arguments as Map)['groupId'] as String;
    if (c.method == 'saveWidgetData') {
      if (widgetFails) throw PlatformException(code: '-7');
      _saved[(c.arguments as Map)['id'] as String] = (c.arguments as Map)['data'];
    }
    return c.method == 'initiallyLaunchedFromHomeWidget' ? null : true;
  });
  await t.runAsync(() => SyncService.instance.init());
  await t.pumpWidget(MaterialApp(key: UniqueKey(), home: const SanadShell()));
  await _settle(t);
}

HomeScreen _home(WidgetTester t) => t.widget(find.byType(HomeScreen));

Future<void> _recite(WidgetTester t) async {
  _home(t).onOpenRecitation();
  await t.pump();
  final done = t.widget<RecitationScreen>(find.byType(RecitationScreen)).onCompleted;
  done();
  done(); // ضغطة مزدوجة لا تُحتسب مرتين
  await _settle(t);
}

void main() {
  const surah80 = WirdPlan(mode: StartMode.surah, startSurah: 78, currentSurah: 80);

  testWidgets('فشل الودجت لا يغيّر الورد المعروض', (t) async {
    await _boot(t, surah80, [80], widgetFails: true);
    expect(_home(t).wird.surahNumber, 80);
  });

  testWidgets('iOS يضبط App Group', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await _boot(t, surah80, [80]);
    debugDefaultTargetPlatformOverride = null;
    expect(_appGroup, 'group.com.sanad.app');
    expect(_saved['wird_text'], isNotEmpty);
  });

  testWidgets('بدون إنترنت: رسالة خطأ ولا تخطّي', (t) async {
    await _boot(t, const WirdPlan(mode: StartMode.juz, startJuz: 5, juzCursor: 5), []);
    expect(find.byType(LoadErrorView), findsOneWidget);
    await t.tap(find.text('التسميع'));
    await t.pump();
    expect(find.byType(RecitationScreen), findsNothing);
    expect(SyncService.instance.loadPlan().juzCursor, 5);
  });

  testWidgets('الإخلاص تعمل بدون إنترنت', (t) async {
    await _boot(t, const WirdPlan(), []);
    expect(_home(t).wird.surahNumber, 112);
  });

  testWidgets('مراجعة ورد قديم لا تحرّك العلامة', (t) async {
    await _boot(t, surah80, [80]);
    await _recite(t);
    expect(_home(t).plan.chunkIdx, 1);
    expect(_home(t).plan.monthlyPoints, 2); // فتح + ورد
    _home(t).onPrev();
    await t.pump();
    await _recite(t);
    expect(_home(t).plan.chunkIdx, 1);
    expect(_home(t).isBookmarkedWird, true);
  });

  testWidgets('نهاية السورة تنقل للتالية', (t) async {
    await _boot(t, surah80.copyWith(chunkIdx: 2), [80, 81]);
    await _recite(t);
    expect(_home(t).wird.surahNumber, 81);
    expect(_home(t).plan.chunkIdx, 0);
  });

  testWidgets('حفظ إعداد لا يعيد التقدم، وتغيير البداية يعيده', (t) async {
    await _boot(t, surah80.copyWith(chunkIdx: 2), [78, 80]);
    await t.tap(find.text('الإعدادات'));
    await _settle(t);
    await t.tap(find.byType(SwitchListTile).first);
    await t.pump();
    await t.tap(find.text('حفظ الإعدادات وتحديث الورد'));
    await _settle(t);
    WirdPlan plan() => t.widget<SettingsScreen>(find.byType(SettingsScreen)).plan;
    expect((plan().currentSurah, plan().chunkIdx, plan().cloudSyncEnabled), (80, 2, false));
    await t.tap(find.textContaining('الرجوع لأول نقطة البداية'));
    await _settle(t);
    expect((plan().currentSurah, plan().chunkIdx), (78, 0));
  });

  testWidgets('كل ١٠٠ نقطة تغيّر شكل الودجت، واختيار المستخدم يبقى', (t) async {
    final today = WirdPlan.dayKey(DateTime.now());
    await _boot(t, surah80.copyWith(guestPoints: 99, lastDailyOpenDate: today, statsMonth: today.substring(0, 7)), [80]);
    expect(_saved['widget_theme'], 'classic');
    await _recite(t);
    expect((_home(t).plan.totalPoints, _saved['widget_theme']), (100, 'emerald'));
    expect(find.textContaining('مبارك! وصلت 100'), findsOneWidget);
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'الذهب الأندلسي · 200')).onSelected, isNull);
    await t.tap(find.widgetWithText(ChoiceChip, 'كريمي كلاسيكي'));
    await _settle(t);
    expect(_saved['widget_theme'], 'classic');
    await _recite(t);
    expect((_home(t).plan.totalPoints, _saved['widget_theme']), (101, 'classic'));
  });

  test('الأشكال تعتمد على الإجمالي لا على نقاط الشهر', () {
    expect([0, 99, 100, 399, 400, 5000].map((n) => WidgetTheme.forPoints(n).index), [0, 0, 1, 3, 4, 4]);
    final p = const WirdPlan(guestPoints: 150, monthlyPoints: 150, statsMonth: '2026-01').openedOn(DateTime(2026, 2, 1));
    expect((p.monthlyPoints, p.totalPoints, p.unlockedTheme), (1, 151, WidgetTheme.emerald));
    expect(WirdPlan.fromMap({'monthlyPoints': 120}).totalPoints, 120);
    expect(WirdPlan.fromMap({'monthlyPoints': 5, 'totalPoints': 130, 'widgetTheme': 'classic'}).themeTier, 1);
  });

  test('تقدم الحساب يروح للسحابة ويرجع كما هو', () {
    var p = const WirdPlan(refCode: 'SANAD-ABCD2345', mode: StartMode.surah, startSurah: 67, username: 'أحمد')
        .withRecited([3, 1, 2, 9], DateTime(2026, 1, 31), guest: false, surahFinished: true)
        .withServerPoints('2026-01', 140);
    expect((p.widgetTheme, p.themeTier, p.guestPoints), (WidgetTheme.emerald, 1, 0));
    final cloud = planToCloud(p);
    expect((cloud['stats'] as Map)['memorized'], '1-3,9');
    expect((cloud['stats'] as Map)['weekWirds'], [1, 0, 0, 0, 0, 0, 0]); // 31 يناير 2026 سبت
    expect(planFromCloud(cloud, const WirdPlan()).toMap(), p.toMap());
    // اختيار شكل أقدم لا يُلغى مع كل نقطة
    p = p.copyWith(widgetTheme: WidgetTheme.classic).withServerPoints('2026-01', 141);
    expect(p.widgetTheme, WidgetTheme.classic);
    // حساب ويب قديم: عدد آيات بدون قائمة، وثيم مفتوح بالمشاركات
    final old = planFromCloud({'stats': {'ayahsMemorized': 77, 'sharesCount': 3}, 'settings': {'widgetTheme': 'gold'}}, const WirdPlan());
    expect((old.totalCompletedAyahs, old.unlockedTheme, old.widgetTheme), (77, WidgetTheme.gold, WidgetTheme.gold));
    expect(old.withRecited([1, 2], DateTime(2026), guest: false).totalCompletedAyahs, 79);
  });

  test('كود الدعوة القديم المشترك يُستبدل بكود خاص', () {
    expect(WirdPlan.fromMap({'refCode': 'SANAD'}).refCode, matches(r'^SANAD-[A-Z0-9]{8}$'));
  });

  test('السلسلة والشهر', () {
    final d = DateTime(2026, 1, 30, 23);
    var p = const WirdPlan().openedOn(d).withRecited([1], d).withRecited([1, 2], d);
    expect((p.streakDays, p.monthAyahs, p.monthlyPoints), (1, 2, 3));
    p = p.copyWith(refCode: 'SANAD-ABCD2345').withRecited([3], DateTime(2026, 1, 31, 1));
    expect(p.streakDays, 2);
    p = p.openedOn(DateTime(2026, 2, 1));
    expect((p.monthlyPoints, p.monthAyahs, p.currentStreak(DateTime(2026, 2, 1))), (1, 0, 2));
    expect(p.currentStreak(DateTime(2026, 2, 2)), 0);
    expect(p.withRecited([4], DateTime(2026, 2, 5)).streakDays, 1);
    expect(WirdPlan.fromMap(p.toMap()).toMap(), p.toMap());
  });

  test('السور المكتملة من الآيات الفعلية', () {
    expect(surahAyahCounts.fold<int>(0, (a, b) => a + b), 6236);
    expect(countCompletedSurahs([1, 2, 3, 4, 5, 6, 7, 6222, 6223, 6224, 6225, 6226]), 2);
  });
}
