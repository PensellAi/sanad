import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanad/services/moderation_service.dart';
import 'package:sanad/services/leaderboard_service.dart';
import 'package:sanad/screens/owner_card.dart';
import 'package:sanad/screens/leaderboard_screen.dart';
import 'package:sanad/main.dart';
import 'package:sanad/models/cloud_progress.dart';
import 'package:sanad/models/quran_meta.dart';
import 'package:sanad/models/reciter.dart';
import 'package:sanad/models/widget_theme.dart';
import 'package:sanad/models/wird_plan.dart';
import 'package:sanad/models/wird_source.dart';
import 'package:sanad/screens/account_card.dart';
import 'package:sanad/screens/home_screen.dart';
import 'package:sanad/screens/load_error_view.dart';
import 'package:sanad/screens/invite_dialog.dart';
import 'package:sanad/screens/recitation_screen.dart';
import 'package:sanad/screens/reminders_card.dart';
import 'package:sanad/screens/settings_screen.dart';
import 'package:sanad/services/audio_service.dart';
import 'package:sanad/services/audio_store.dart';
import 'package:sanad/services/cloud_service.dart';
import 'package:sanad/services/quran_api_service.dart';
import 'package:sanad/services/reminders.dart';
import 'package:sanad/services/sync_service.dart';
import 'package:sanad/services/update_service.dart';
import 'package:just_audio/just_audio.dart';

// سور وهمية: كل سورة 6 آيات × 10 كلمات = 3 أوراد. أي سورة أخرى يفشل تحميلها.
void _fakeSurahs(List<int> surahs) {
  QuranApiService.testSource = (kind, s) async {
    if (kind != 'surah' || !surahs.contains(s)) throw Exception('not available');
    return {
      'number': s,
      'name': 'سورة $s',
      'ayahs': [
        for (var a = 1; a <= 6; a++)
          {'number': s * 100 + a, 'numberInSurah': a, 'juz': 30, 'page': 1, 'surah': {'number': s, 'name': 'سورة $s'}, 'text': List.filled(10, 'كلمة').join(' ')},
      ],
    };
  };
  QuranApiService.testStart = (ayah) => ayah.isOdd;
  addTearDown(() => QuranApiService.testSource = QuranApiService.testStart = null);
}

const _channel = MethodChannel('home_widget');
final _saved = <String, Object?>{};
String? _appGroup;

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

class _FakeModeration extends ModerationService {
  final log = <String>[];
  var _reports = <NameReport>[(uid: 'b', name: 'اسم وحش', ids: ['b_1', 'b_2'])];
  final _off = <String, String>{};

  @override
  Future<void> report(String uid, String name) async => log.add('report $uid $name');
  @override
  Future<int> countUsers() async => 2;
  @override
  Future<List<NameReport>> reports() async => _reports;
  @override
  Future<Map<String, String>> hiddenNames() async => {..._off};
  @override
  Future<List<AppUser>> users(String after) async => [
        (uid: 'a', name: '', email: 'old@t.test', ayahs: 4, lastSeen: null),
        (uid: 'b', name: 'منى', email: 'mona@t.test', ayahs: 30, lastSeen: DateTime(2026, 12, 29)),
      ];
  @override
  Future<void> resolve(NameReport r, {required bool hide}) async {
    log.add('${hide ? 'hide' : 'ignore'} ${r.uid} ${r.name}');
    if (hide) _off[r.uid] = r.name;
    _reports = [];
  }

  @override
  Future<void> restore(String uid) async {
    log.add('restore $uid');
    _off.remove(uid);
  }
}

Future<void> _boot(WidgetTester t, WirdPlan plan, List<int> surahs, {bool widgetFails = false, DateTime? quizSeen}) async {
  t.view.physicalSize = const Size(1200, 5000);
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'sanad_wird_plan_v2': jsonEncode(plan.toMap()), 'sanad_raw_surah_v3_1': 'old',
    'sanad_quiz_seen': (quizSeen ?? DateTime.now()).millisecondsSinceEpoch});
  _fakeSurahs(surahs);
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

void _openFromWidget(String uri) => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
    'home_widget/updates', const StandardMethodCodec().encodeSuccessEnvelope(uri), (_) {});

class _FakePlayer extends Fake implements AudioPlayer {
  final state = StreamController<ProcessingState>.broadcast();
  final urls = <int>[];
  Set<int> broken = {};
  @override
  Stream<ProcessingState> get processingStateStream => state.stream;
  @override
  Stream<bool> get playingStream => const Stream.empty();
  @override
  Future<Duration?> setUrl(String url, {Map<String, String>? headers, Duration? initialPosition, bool preload = true, dynamic tag}) async {
    urls.add(int.parse(url.split('/').last.split('.').first));
    if (broken.contains(urls.last)) throw Exception('404');
    return null;
  }

  final files = <String>[];
  @override
  Future<Duration?> setFilePath(String filePath, {Duration? initialPosition, bool preload = true, dynamic tag}) async {
    files.add(filePath.split('/').last);
    return null;
  }

  @override
  Future<void> play() async {}
  @override
  Future<void> stop() async {}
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
    _home(t).nav.onPrev!();
    await _settle(t);
    expect((_home(t).nav.isToday, _home(t).wird.globalAyahNumbers.first), (false, 8001));
    await _recite(t); // يبقى في التسميع ويدخل على الورد التالي، وهو ورد اليوم
    final screen = t.widget<RecitationScreen>(find.byType(RecitationScreen));
    expect((screen.nav.isToday, screen.wird.globalAyahNumbers.first), (true, 8003));
    expect(SyncService.instance.loadPlan().chunkIdx, 1);
  });

  testWidgets('ورد اليوم أول ورد لسه ما اتحفظش، حتى لو اتسمّع من التقليب، والرجوع للبداية يراجع', (t) async {
    // الحساب محفوظ فيه ٦ سور من آخر المصحف، والعلامة في أول الخطة
    const order = QuranApiService.shortSurahOrder;
    final all = [for (var s = 1; s <= 114; s++) s];
    List<int> ayahs(Iterable<int> surahs) => [for (final s in surahs) for (var a = 1; a < 100; a++) s * 100 + a];
    final six = ayahs(order.take(6));
    final plan = WirdPlan(memorizedGlobalAyahs: six, totalCompletedAyahs: six.length);
    await _boot(t, plan, all);
    expect([_home(t).nav.isToday, _home(t).wird.surahNumber, SyncService.instance.loadPlan().shortOrderIdx], [true, order[6], 6]);
    // سمّع اللي بعده من التقليب: العلامة تفضل على أول ورد ناقص، ولما يكمله تعدّي الاتنين
    final today = _home(t).wird.globalAyahNumbers;
    _home(t).nav.onNext!();
    await _settle(t);
    final ahead = _home(t).wird.globalAyahNumbers;
    await t.tap(find.text('التسميع'));
    await _settle(t);
    RecitationScreen screen() => t.widget(find.byType(RecitationScreen));
    await screen().onCompleted();
    await _settle(t);
    screen().nav.onToday();
    await _settle(t);
    expect(screen().wird.globalAyahNumbers, today);
    await screen().onCompleted();
    await _settle(t);
    expect([today, ahead], isNot(contains(_home(t).wird.globalAyahNumbers)));
    // رجع للبداية بنفسه
    await _boot(t, plan.withReviewing(true), all);
    expect([_home(t).wird.surahNumber, SyncService.instance.loadPlan().reviewing], [order[0], true]);
    // حفظ الخطة كلها: لا يلف بلا نهاية
    await _boot(t, WirdPlan(memorizedGlobalAyahs: ayahs(all)), all);
    expect([_home(t).wird.surahNumber, SyncService.instance.loadPlan().reviewing], [order[0], true]);
  });

  testWidgets('السابق والتالي يعبران بين السور، وزر يرجع لورد اليوم', (t) async {
    await _boot(t, surah80, [79, 80, 81]);
    List<int> at() => [_home(t).wird.surahNumber, _home(t).wird.globalAyahNumbers.first];
    _home(t).nav.onPrev!();
    await _settle(t);
    expect(at(), [79, 7905]);
    for (var i = 0; i < 4; i++) {
      await t.tap(find.text('التالي'));
      await _settle(t);
    }
    expect(at(), [81, 8101]);
    await t.tap(find.text('ارجع لورد اليوم'));
    await _settle(t);
    expect([at(), _home(t).nav.isToday], [[80, 8001], true]);
    expect(SyncService.instance.loadPlan().currentSurah, 80);
    for (var i = 0; i < 4; i++) {
      _home(t).nav.onPrev!();
      await _settle(t);
    }
    expect([at(), find.textContaining('تعذّر تحميل الورد').evaluate().length], [[79, 7901], 1]); // 78 غير محمّلة
  });

  testWidgets('السور القصيرة: السابق والتالي شغالين رغم أن كل سورة ورد واحد', (t) async {
    await _boot(t, const WirdPlan(shortOrderIdx: 1), [112, 113, 114]);
    expect([_home(t).wird.surahNumber, _home(t).nav.onPrev != null, _home(t).nav.onNext != null], [113, true, true]);
  });

  testWidgets('تسميع آيات يختارها المستخدم ثم الرجوع لورد اليوم', (t) async {
    await _boot(t, surah80, [2, 80]);
    await t.tap(find.text('التسميع'));
    await t.pump();
    RecitationScreen screen() => t.widget(find.byType(RecitationScreen));
    screen().onOpenRange(const RangesSource([AyahRange.surah(2, 2, 6)]), play: false);
    await _settle(t);
    expect([screen().wird.globalAyahNumbers.first, screen().wird.showBasmalah, screen().nav.label], [202, false, 'اختيارك']);
    final parts = [...screen().wird.globalAyahNumbers];
    while (screen().nav.onNext != null) {
      await screen().onCompleted();
      await _settle(t);
      parts.addAll(screen().wird.globalAyahNumbers);
    }
    expect(parts, [202, 203, 204, 205, 206]);
    await screen().onCompleted();
    await _settle(t);
    expect([screen().nav.isToday, screen().wird.surahNumber], [true, 80]);
    final plan = SyncService.instance.loadPlan();
    expect([plan.chunkIdx, plan.memorizedGlobalAyahs, plan.sharedStats['surahsCompleted'] ?? 0], [0, [202, 203, 204, 205, 206], 0]);
  });

  testWidgets('اختيار الآيات من شاشة موبايل صغيرة', (t) async {
    t.view
      ..physicalSize = const Size(340, 1600)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await _boot(t, surah80, [1, 80]);
    await t.tap(find.text('التسميع'));
    await t.pump();
    await t.tap(find.text('آية 1'));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('آية 3')));
    await t.pumpAndSettle();
    await t.tap(find.text('أسمّعها'));
    await _settle(t);
    expect(t.widget<RecitationScreen>(find.byType(RecitationScreen)).wird.globalAyahNumbers.first, 103);
  });

  testWidgets('سؤال الدعوة: كود غلط يفضل مفتوح، ورابط كامل يتقبل', (t) async {
    String? result = 'لسه';
    final asked = <String>[];
    await t.pumpWidget(MaterialApp(home: Builder(builder: (context) => TextButton(
          onPressed: () async => result = await showDialog<String>(context: context, builder: (_) => InviteDialog(check: (c) async {
                asked.add(c);
                return c == 'SANAD-ABCD2345' ? 'friend' : null;
              })),
          child: const Text('افتح'),
        ))));
    await t.tap(find.text('افتح'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'كلام');
    await t.tap(find.text('احسبله الدعوة'));
    await t.pumpAndSettle();
    expect(find.textContaining('مش صح'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'https://pensellai.github.io/sanad/?ref=sanad-abcd2345');
    await t.tap(find.text('احسبله الدعوة'));
    await t.pumpAndSettle();
    expect([result, asked.last, find.byType(InviteDialog).evaluate().length], ['friend', 'SANAD-ABCD2345', 0]);
    await t.tap(find.text('افتح'));
    await t.pumpAndSettle();
    await t.tap(find.text('محدش دعاني، كمّل'));
    await t.pumpAndSettle();
    expect(result, null);
  });

  testWidgets('الإشعارات مقفولة من الموبايل: ننبّهه في أول صفحة، ونسكت لو أجّل', (t) async {
    const channel = MethodChannel('sanad/reminders');
    final calls = <String>[];
    var allowed = false;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c.method);
      return c.method == 'allowed' ? allowed : c.method == 'batteryLimited' ? true : null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await _boot(t, surah80.copyWith(chunkIdx: 2, memorizedGlobalAyahs: [8001, 8002, 8003, 8004], totalCompletedAyahs: 4), [79, 80, 81]);
    expect(find.text('شغّلها'), findsNothing); // تنبيه التسجيل الأول، ومش الاتنين مع بعض
    await t.tap(find.text('بعدين'));
    await _settle(t);
    await t.tap(find.text('تقاريري').last);
    await _settle(t);
    await t.tap(find.text('ورد اليوم').last);
    await _settle(t);
    expect(find.text('شغّلها'), findsOneWidget);
    await t.tap(find.text('شغّلها'));
    expect(calls, contains('openSettings'));
    await t.tap(find.text('بعدين'));
    await _settle(t);
    expect(find.text('شغّلها'), findsNothing);

    allowed = true;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: RemindersCard(plan: surah80, onChanged: (_) {})))));
    await _settle(t);
    await t.tap(find.text('افتح صفحة سند في الإعدادات'));
    expect(calls, contains('openAppInfo'));
  });

  testWidgets('الصوت يدخل على الورد التالي ويعرضه، أو يكرر نفس الورد', (t) async {
    final player = _FakePlayer();
    SanadAudioService.newPlayer = () => player;
    await _boot(t, surah80.copyWith(chunkIdx: 2, memorizedGlobalAyahs: [8001, 8002, 8003, 8004]), [79, 80, 81]);
    Future<void> ayahEnds() async {
      player.state.add(ProcessingState.completed);
      await _settle(t);
    }

    _home(t).onTogglePlay();
    await _settle(t);
    await ayahEnds();
    await ayahEnds(); // آخر آية في 80
    expect([player.urls, _home(t).wird.surahNumber], [[8005, 8006, 8101], 81]);
    _home(t).nav.onNext!(); // الصوت يتبع المستخدم
    await _settle(t);
    expect(player.urls.last, 8103);
    _home(t).onPlayMode(AudioMode.repeatOne);
    await _settle(t);
    await ayahEnds();
    await ayahEnds();
    expect(player.urls.sublist(4), [8104, 8103]);
    _home(t).onTogglePlay();
    await _settle(t);
    final n = player.urls.length;
    await ayahEnds();
    expect([player.urls.length, SanadAudioService.instance.isPlaying.value], [n, false]);
  });

  testWidgets('اختيار التشغيل واحد من تلاتة، والتسميع يوقف الصوت، و«شغّلها أسمعها» تفتح صفحة الورد', (t) async {
    final player = _FakePlayer();
    SanadAudioService.newPlayer = () => player;
    await _boot(t, surah80.copyWith(memorizedGlobalAyahs: [1, 2, 3], audioMode: AudioMode.playMemorized), [1, 80]);
    final audio = SanadAudioService.instance;
    await audio.stop();
    Future<int> plays() async {
      _home(t).onTogglePlay();
      await _settle(t);
      return audio.current.value;
    }

    _home(t).onPlayMode(AudioMode.repeatOne);
    await _settle(t);
    expect([_home(t).playMode, SyncService.instance.repeatOne, await plays()], [AudioMode.repeatOne, true, 8001]); // مش المحفوظ
    await t.tap(find.text('التسميع'));
    await _settle(t);
    expect([audio.isPlaying.value, find.text('تشغيل').evaluate().length], [false, 0]);
    t.widget<RecitationScreen>(find.byType(RecitationScreen)).onOpenRange(const RangesSource([AyahRange.surah(80, 3, 4)]), play: true);
    await _settle(t);
    expect([find.byType(HomeScreen).evaluate().length, _home(t).wird.globalAyahNumbers.first, audio.isPlaying.value], [1, 8003, true]);
    await audio.stop();
    _home(t).nav.onToday();
    await _settle(t);
    _home(t).onPlayMode(AudioMode.playMemorized);
    await _settle(t);
    expect([_home(t).playMode, SyncService.instance.repeatOne, SyncService.instance.loadPlan().audioMode], [AudioMode.playMemorized, false, AudioMode.playMemorized]);
    expect(await plays(), isNot(8001)); // كل المحفوظ
    await audio.stop();
  });

  testWidgets('«حفظته» تفتح التسميع والمايك شغال، والتبويب لوحده لا', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugin.csdcorp.com/speech_to_text'), (_) async => true);
    await _boot(t, surah80, [80]);
    await t.tap(find.text('التسميع'));
    await _settle(t);
    expect(find.byTooltip('وقف التسميع'), findsNothing);
    await t.tap(find.text('ورد اليوم').last);
    await _settle(t);
    await t.tap(find.text('حفظته').first);
    await _settle(t);
    expect(find.byTooltip('وقف التسميع'), findsOneWidget);
    await t.tap(find.byTooltip('وقف التسميع'));
    await _settle(t);
    expect(find.byTooltip('ابدأ التسميع'), findsOneWidget);
  });

  testWidgets('الودجت: قائمة الأوراد، وفتح الورد المعروض فيه', (t) async {
    await _boot(t, surah80, [79, 80, 81]);
    await _settle(t);
    final list = jsonDecode(_saved['wird_list'] as String) as List;
    expect([list.length, _saved['wird_today_idx'], (list[4]['urls'] as String).contains('/8003.mp3')], [9, 3, true]);
    _openFromWidget('sanad://recite?ayah=8101');
    await _settle(t);
    expect(t.widget<RecitationScreen>(find.byType(RecitationScreen)).wird.surahNumber, 81);
  });

  testWidgets('شريط التحديث: ضغطة واحدة تنزّل وتعرض النسبة', (t) async {
    const channel = MethodChannel('sanad/update');
    final messenger = t.binding.defaultBinaryMessenger;
    final download = Completer<void>();
    var installs = 0;
    messenger.setMockMethodCallHandler(channel, (c) async {
      if (c.method == 'install') installs++;
      return c.method == 'install' ? download.future : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await _boot(t, surah80, [80]);
    expect(find.textContaining('تحديث جديد'), findsNothing);
    UpdateService.instance.available.value = true;
    addTearDown(() => UpdateService.instance.available.value = false);
    await t.pump();
    await t.tap(find.text('هناك تحديث جديد — اضغط هنا'));
    await t.pump();
    await messenger.handlePlatformMessage(channel.name, const StandardMethodCodec().encodeMethodCall(const MethodCall('progress', 42)), (_) {});
    await t.pump();
    await t.tap(find.textContaining('42٪'), warnIfMissed: false);
    expect(installs, 1);
    download.complete();
    await _settle(t);
    expect(find.text('هناك تحديث جديد — اضغط هنا'), findsOneWidget); // لو رجع بدون تثبيت
    await t.tap(find.text('التسميع'));
    await t.pump();
    expect(find.textContaining('تحديث جديد'), findsNothing);
  });

  testWidgets('آية لا تعمل: نجرب السيرفر البديل، ونتوقف لو الخدمة واقفة', (t) async {
    final player = _FakePlayer()..broken = {6001};
    SanadAudioService.newPlayer = () => player;
    final audio = SanadAudioService.forTest();
    unawaited(audio.play([6001, 6002, 6003]));
    await t.pump();
    expect(player.urls, [6001]);
    await t.pump(const Duration(seconds: 1));
    expect([player.urls, audio.isPlaying.value], [[6001, 89008], true]);
    player.broken = {6001, 6002, 6003, for (var i = 89000; i < 89031; i++) i};
    player.urls.clear();
    await audio.stop();
    unawaited(audio.play([6001, 6002, 6003]));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect([player.urls.length, audio.isPlaying.value], [6, false]);
      expect([1, 262, 6236].map((a) => otherAudioSource(Reciter.all.first, a)).map((u) => u.split('/').last), ['001001.mp3', '002255.mp3', '114006.mp3']);
  });

  test('التلاوة تنزل على الجهاز، وتكمل من مكانها بعد انقطاع النت', () async {
    final dir = Directory.systemTemp.createTempSync('sanad_audio');
    addTearDown(() => dir.deleteSync(recursive: true));
    var online = true;
    final asked = <int>[];
    AudioStore make() => AudioStore(directory: dir, fetch: (url, to) async {
          final ayah = int.parse(url.split('/').last.replaceFirst('.mp3', ''));
          asked.add(ayah);
          await to.writeAsString('half');
          if (!online) throw const SocketException('offline');
          await to.writeAsString('mp3 $ayah');
        });
    final store = make();
    await store.init();
    expect(await store.downloadAll([1, 2, 3]), true);
    expect([store.savedCount.value, File(store.pathOf(2)!).readAsStringSync(), store.pathOf(4)], [3, 'mp3 2', null]);
    online = false;
    expect(await store.downloadAll([for (var i = 1; i <= 50; i++) i]), false);
    expect([store.savedCount.value, store.download.value, asked.toSet().length < 12], [3, null, true]);
    online = true;
    asked.clear();
    final reopened = make();
    await reopened.init();
    await reopened.keepReady([1, 2, 3, 4]);
    expect([asked, reopened.has(4), dir.listSync().where((f) => f.path.endsWith('.part')).length], [[4], true, 0]);
    await reopened.deleteAll();
    expect([reopened.savedCount.value, dir.listSync().length], [0, 0]);
  }, timeout: const Timeout(Duration(seconds: 20)));

  testWidgets('بدون نت: التشغيل من ملفات الجهاز', (t) async {
    final dir = Directory.systemTemp.createTempSync('sanad_audio');
    addTearDown(() => dir.deleteSync(recursive: true));
    final player = _FakePlayer()..broken = {6002, 6003, for (var i = 89000; i < 89031; i++) i};
    SanadAudioService.newPlayer = () => player;
    final audio = SanadAudioService.forTest(AudioStore(directory: dir, fetch: (_, to) => to.writeAsString('x')));
    await t.runAsync(() async {
      await audio.store.init();
      await audio.store.downloadAll([6001]);
    });
    var unavailable = 0;
    audio.onUnavailable = () => unavailable++;
    unawaited(audio.play([6001]));
    await t.pump();
    expect([player.files, player.urls, audio.isPlaying.value], [['6001.mp3'], <int>[], true]);
    unawaited(audio.play([6002, 6003]));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect([unavailable, audio.isPlaying.value], [1, false]);
  });

  testWidgets('تذكير التسجيل: بعد أول ورد فقط، و«بعدين» تخفيه أسبوعاً', (t) async {
    final reminder = find.textContaining('سجّل دخولك عشان');
    await _boot(t, surah80, [80]);
    expect(reminder, findsNothing);
    await _recite(t);
    expect(reminder, findsOneWidget);
    await t.tap(find.text('بعدين'));
    await _settle(t);
    expect(reminder, findsNothing);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('sanad_sign_in_later', DateTime.now().subtract(const Duration(days: 8)).millisecondsSinceEpoch);
    t.view.physicalSize = const Size(2400, 5000); // خط الاختبار أعرض من الخط الحقيقي
    await t.pump();
    await t.tap(find.text('الترتيب'));
    await t.pump();
    await t.tap(find.text('ورد اليوم').last);
    await _settle(t);
    expect(reminder, findsOneWidget);
    await t.tap(find.text('سجّل دخول'));
    await _settle(t);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  test('حفظ على جهازين بدون نت يُجمع ولا يضيع منه شيء', () {
    final day1 = DateTime(2026, 1, 30), day2 = DateTime(2026, 1, 31);
    final phone = const WirdPlan(chunkIdx: 1).withRecited([1, 2], day2, guest: false);
    final cloud = const WirdPlan(chunkIdx: 5).withRecited([2, 3, 4], day1, guest: false);
    for (final m in [mergeOffline(phone, cloud), mergeOffline(cloud, phone)]) {
      expect([m.memorizedGlobalAyahs, m.totalCompletedAyahs, m.monthAyahs, m.chunkIdx, m.lastWirdDate],
          [[1, 2, 3, 4], 4, 4, 5, '2026-01-31']);
    }
    expect(mergeOffline(phone, phone).toMap(), phone.toMap());
  });

  test('النقاط المنتظرة محفوظة لكل حساب', () async {
    SharedPreferences.setMockInitialValues({});
    final sync = SyncService.instance;
    await sync.init();
    await sync.setPendingPoints('a', 250);
    await sync.setPendingQuizzes('a', 9);
    expect([sync.pendingQuizzes('a'), sync.pendingQuizzes('b')], [3, 0]);
    expect([sync.pendingPoints('a'), sync.pendingPoints('b')], [100, 0]);
    await sync.forget('a');
    expect([sync.pendingPoints('a'), sync.pendingQuizzes('a')], [0, 0]);
  });

  test('نص المصحف المرفق كامل، والسور والأجزاء مقسومة صح', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final api = QuranApiService.instance;
    final surahs = await api.fetchAllSurahs();
    expect([for (final s in surahs) s.numberOfAyahs], surahAyahCounts);
    List<int> ids(List<DailyWird> w) => [for (final x in w) ...x.globalAyahNumbers];
    final all = List.generate(6236, (i) => i + 1);
    expect([for (var s = 1; s <= 114; s++) ...ids(await api.fetchSurahChunks(s))], all);
    expect([for (var j = 1; j <= 30; j++) ...ids(await api.fetchJuzChunks(j))], all);
    expect((await api.fetchJuzChunks(30)).first.surahNumber, 78);
    expect((await api.fetchSurahChunks(114)).last.pageNumber, 604);
  });

  test('المحفوظ يُقسم لنطاقات متتالية داخل كل سورة', () {
    final r = RangesSource.memorized([6225, 1, 2, 3, 7, 8, 9, 6222, 6223]).ranges;
    expect([for (final x in r) '${x.surah}:${x.from}-${x.to}'], ['1:1-3', '1:7-7', '2:1-2', '112:1-2', '112:4-4']);
  });

  testWidgets('نهاية السورة تنقل للتالية', (t) async {
    await _boot(t, surah80.copyWith(chunkIdx: 2, memorizedGlobalAyahs: [8001, 8002, 8003, 8004]), [80, 81]);
    await _recite(t);
    expect(_home(t).wird.surahNumber, 81);
    expect(_home(t).plan.chunkIdx, 0);
  });

  testWidgets('حفظ إعداد لا يعيد التقدم، وتغيير البداية يعيده', (t) async {
    await _boot(t, surah80.copyWith(chunkIdx: 2, memorizedGlobalAyahs: [8001, 8002, 8003, 8004]), [78, 80]);
    t.view.physicalSize = const Size(1200, 7000);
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

  test('لكل قارئ ملفاته، والرجوع لقارئ سابق يجدها، والمسح يمسح الكل', () async {
    final dir = await Directory.systemTemp.createTemp('reciters');
    final urls = <String>[];
    final store = AudioStore(directory: dir, fetch: (url, to) async {
      urls.add(url);
      await to.writeAsString('x');
    });
    await store.init();
    await store.downloadAll([1, 2]);
    final husary = Reciter.of('ar.husary');
    await store.useReciter(husary);
    expect([store.savedCount.value, store.has(1)], [0, false]);
    await store.downloadAll([2]);
    expect(store.pathOf(2), '${dir.path}/ar.husary/2.mp3');
    expect(urls.last, 'https://cdn.islamic.network/quran/audio/64/ar.husary/2.mp3');
    expect(await store.sizeInBytes(), 3);
    await store.useReciter(Reciter.of('مش موجود'));
    expect([store.savedCount.value, store.pathOf(1)], [2, '${dir.path}/1.mp3']);
    await store.deleteAll();
    expect(await store.sizeInBytes(), 0);
    expect(planFromCloud(planToCloud(WirdPlan(reciter: husary.id)), const WirdPlan()).reciter, husary.id);
    await dir.delete(recursive: true);
  });

  testWidgets('زرار تثبيت الودجت ظاهر في صفحة الورد فوق الأشكال، وفي الإعدادات', (t) async {
    await _boot(t, const WirdPlan(), [112]);
    final pin = find.text('تثبيت الودجت على الشاشة الرئيسية');
    expect(t.getTopLeft(pin).dy, lessThan(t.getTopLeft(find.textContaining('إجمالي نقاطك')).dy));
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (c) async {
      calls.add(c.method);
      return true;
    });
    await t.tap(pin);
    await _settle(t);
    expect(calls, contains('requestPinWidget'));
    await t.tap(find.text('الإعدادات'));
    await _settle(t);
    await t.scrollUntilVisible(pin, 200, scrollable: find.byType(Scrollable).last);
  });

  testWidgets('الدخول بالإيميل مقفول لحد ما يتطلب، وبيوضح إنها كلمة مرور سند', (t) async {
    CloudService.instance.available = true;
    addTearDown(() => CloudService.instance.available = false);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: AccountCard(signedIn: false)))));
    expect(find.textContaining('كلمة مرور خاصة بسند'), findsNothing);
    await t.tap(find.text('أو ادخل بإيميل وكلمة مرور'));
    await t.pump();
    expect(find.textContaining('كلمة مرور خاصة بسند'), findsOneWidget);
    await t.tap(find.text('نسيت كلمة المرور؟'));
    await t.pump();
    expect(find.textContaining('اكتب إيميلك الأول'), findsOneWidget);
  });

  testWidgets('كود الدعوة القادم من الموقع يظهر جاهزاً في خانة الدعوة', (t) async {
    const channel = MethodChannel('sanad/invite');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => 'SANAD-ABCD2345');
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await _boot(t, const WirdPlan(), [112]);
    expect(SyncService.instance.invite, 'SANAD-ABCD2345');
    CloudService.instance.available = true;
    addTearDown(() => CloudService.instance.available = false);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: AccountCard(signedIn: false)))));
    expect(find.text('SANAD-ABCD2345'), findsOneWidget);
  });

  testWidgets('زرار الرجوع: من أي صفحة لورد اليوم، ومن ورد اليوم يقفل التطبيق', (t) async {
    await _boot(t, const WirdPlan(), [112]);
    final closed = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      closed.add(c.method);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    int tab() => t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
    await t.tap(find.text('الإعدادات'));
    await _settle(t);
    expect(tab(), 4);
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(tab(), 0);
    expect(closed, isNot(contains('SystemNavigator.pop')));
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(closed, contains('SystemNavigator.pop'));
  });

  group('أسماء الترتيب وصاحب التطبيق', () {
    late _FakeModeration mod;
    setUp(() => ModerationService.instance = mod = _FakeModeration());
    tearDown(() {
      ModerationService.instance = ModerationService();
      LeaderboardService.testLoad = null;
    });

    test('الاسم المخفي: يختفي هو بس، والاسم الجديد يظهر', () {
      final hidden = ModerationService.parseHidden({'names': {'u1': 'وحش', 'x': 5}});
      expect(hidden, {'u1': 'وحش'});
      expect(ModerationService.parseHidden(null), isEmpty);
      LeaderboardEntry e(String uid, String name) => LeaderboardEntry.fromMap(uid, {'username': name, 'monthlyPoints': 3}, hidden);
      expect((e('u1', 'وحش').username, e('u1', 'وحش').nameHidden), ('حافظ للقرآن', true));
      expect((e('u1', 'أحمد').username, e('u1', 'أحمد').nameHidden), ('أحمد', false));
      expect(e('u2', 'وحش').username, 'وحش');
    });

    test('بلاغات نفس الاسم مع بعض، والأكتر أولاً', () {
      final g = ModerationService.group([
        (id: 'a_1', uid: 'a', name: 'س'), (id: 'b_1', uid: 'b', name: 'ص'), (id: 'b_2', uid: 'b', name: 'ص'), (id: 'b_3', uid: 'b', name: 'ع'),
      ]);
      expect([for (final r in g) (r.name, r.ids.length)], [('ص', 2), ('س', 1), ('ع', 1)]);
    });

    testWidgets('إبلاغ: يوصل، والاسم يختفي من الجهاز ويرجع لو حب', (t) async {
      SharedPreferences.setMockInitialValues({});
      await t.runAsync(() => SyncService.instance.init());
      LeaderboardEntry e(String uid, String name, int p) => LeaderboardEntry.fromMap(uid, {'username': name, 'monthlyPoints': p});
      LeaderboardService.testLoad = () async => (top: [e('bad', 'اسم وحش', 9), e('me', 'أنا', 5)], me: null, myRank: null);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: LeaderboardScreen(
          uid: 'me', username: 'أنا', refCode: 'SANAD-ABCD2345', myMonthlyPoints: 5, onUpdateUsername: (_) async {}, onSignIn: () {}))));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.flag_outlined), findsOneWidget, reason: 'مش على اسمي');
      await t.ensureVisible(find.byIcon(Icons.flag_outlined));
      await t.tap(find.byIcon(Icons.flag_outlined));
      await t.pumpAndSettle();
      await t.tap(find.text('إبلاغ عن الاسم'));
      await t.pumpAndSettle();
      expect(mod.log, isEmpty, reason: 'نسأل الأول');
      await t.tap(find.text('إبلاغ'));
      await t.pumpAndSettle();
      expect(mod.log, ['report bad اسم وحش']);
      expect(find.text('اسم وحش'), findsNothing);
      expect(SyncService.instance.hiddenUsers, {'bad'});
      await t.tap(find.byIcon(Icons.flag_outlined));
      await t.pumpAndSettle();
      expect(find.text('إبلاغ عن الاسم'), findsNothing);
      await t.tap(find.text('إظهار الاسم'));
      await t.pumpAndSettle();
      expect(find.text('اسم وحش'), findsOneWidget);
    });

    testWidgets('كارت صاحب التطبيق: العدد، والقائمة، والبلاغات', (t) async {
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: OwnerCard()))));
      await t.pumpAndSettle();
      expect(find.text('المستخدمين المسجّلين: ٢'), findsOneWidget);
      expect(find.text('بلاغات الأسماء (١)'), findsOneWidget);
      await t.tap(find.text('أخفي الاسم'));
      await t.pumpAndSettle();
      expect(mod.log, ['hide b اسم وحش']);
      expect(find.text('مفيش بلاغات.'), findsOneWidget);
      await t.tap(find.text('رجّعه'));
      await t.pumpAndSettle();
      expect(mod.log.last, 'restore b');
      await t.tap(find.text('المستخدمين المسجّلين: ٢'));
      await t.pumpAndSettle();
      final first = t.getTopLeft(find.text('منى')).dy, second = t.getTopLeft(find.text('لسه ما كتبش اسم')).dy;
      expect(first < second, true, reason: 'آخر نشاط أولاً');
      expect(find.textContaining('حافظ ٣٠ آية · آخر نشاط ٢٩/١٢/٢٠٢٦'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'OLD@');
      await t.pumpAndSettle();
      expect(find.text('منى'), findsNothing);
      expect(find.textContaining('old@t.test'), findsOneWidget);
    });
  });

  testWidgets('كارت إذن المايك: يظهر بدون إذن، ويختفي بعد السماح أو الرجوع من الإعدادات', (t) async {
    var allowed = false, grant = false, asked = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sanad/mic'), (c) async {
      if (c.method == 'ask') {
        asked++;
        allowed = grant;
      }
      return allowed;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sanad/mic'), null));
    await _boot(t, const WirdPlan(), [112]);
    await t.tap(find.text('التسميع'));
    await _settle(t);
    final card = find.text('اسمح بالمايك');
    expect(card, findsOneWidget);
    await t.tap(find.byIcon(Icons.mic).first); // زر المايك نفسه يسأل أيضاً
    await _settle(t);
    expect([asked, card.evaluate().length], [1, 1]);
    allowed = true; // سمح من الإعدادات ورجع
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await _settle(t);
    expect(card, findsNothing);
    allowed = false;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(t);
    grant = true;
    await t.tap(card);
    await _settle(t);
    expect(card, findsNothing);
  });

  testWidgets('الاختبار: وحده من غير تبويبات، ٣ نقط ثم ١ ثم ٠، ولحد ٣ اختبارات في اليوم', (t) async {
    await _boot(t, WirdPlan(quizFreq: 'off', memorizedGlobalAyahs: [6222, 6223, 6224, 6225], totalCompletedAyahs: 4), [112]);
    int points() => t.widget<HomeScreen>(find.byType(HomeScreen)).plan.guestPoints;
    final start = points();
    Future<void> quiz() async {
      await t.tap(find.text('التسميع'));
      await _settle(t);
      await t.tap(find.text('ابدأ اختبار مفاجئ من محفوظك'));
      await _settle(t);
      expect(find.text('وقت الاختبار'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    }

    for (final (hints, total) in [(0, 3), (1, 4), (2, 4), (0, 7), (0, 7), (1, 7)]) {
      await quiz();
      expect(find.textContaining('تدريب ليك'), SyncService.instance.scoredQuizzes(DateTime.now()) == 3 ? findsOneWidget : findsNothing);
      await t.tap(find.text('تلميح'));
      await t.pump();
      expect(find.text('تلميح'), findsOneWidget);
      await t.runAsync(() => t.widget<RecitationScreen>(find.byType(RecitationScreen)).onCompleted(hints: hints));
      await _settle(t);
      expect(points() - start, total, reason: '$hints');
    }
    await quiz();
    await t.scrollUntilVisible(find.text('مش دلوقتي، ادخل على سند'), 200, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('مش دلوقتي، ادخل على سند'));
    await _settle(t);
    expect(t.widget<HomeScreen>(find.byType(HomeScreen)).nav.isToday, isTrue);
    await quiz();
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(find.byType(HomeScreen), findsOneWidget);
    await t.tap(find.text('تقاريري'));
    await _settle(t);
    for (final x in ['نقاطك', 'إنجاز الأسبوع', 'إنجاز الشهر', 'شارك سند مع عيلتك وأصحابك']) {
      await t.scrollUntilVisible(find.text(x), 200, scrollable: find.byType(Scrollable).last);
    }
  });

  testWidgets('فات ميعاد الاختبار: يفتح عليه مباشرة مرة واحدة', (t) async {
    const plan = WirdPlan(memorizedGlobalAyahs: [6222, 6223, 6224, 6225], totalCompletedAyahs: 4);
    await _boot(t, plan, [112], quizSeen: DateTime.now().subtract(const Duration(days: 3)));
    expect(find.text('وقت الاختبار'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(DateTime.now().difference(SyncService.instance.quizSeenAt!).inMinutes, 0);
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(find.byType(HomeScreen), findsOneWidget);
    Future<void> reopen() async {
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await _settle(t);
    }

    await reopen();
    expect(find.text('وقت الاختبار'), findsNothing, reason: 'shown already');
    await SyncService.instance.setQuizSeen(DateTime.now().subtract(const Duration(days: 3)));
    await reopen();
    expect(find.text('وقت الاختبار'), findsOneWidget);
  });

  group('notifications and surprise quiz', () {
    const memorized = WirdPlan(memorizedGlobalAyahs: [6222, 6223, 6224, 6225]);
    // الأربعاء ٢ ديسمبر ٢٠٢٦، ٩ الصبح
    final now = DateTime(2026, 12, 2, 9);

    test('quotes are copied from the Quran file, word for word', () {
      final quran = jsonDecode(File('assets/quran/quran-v1.json').readAsStringSync())['surahs'] as List;
      final messages = jsonDecode(File('assets/messages.json').readAsStringSync()) as Map<String, dynamic>;
      const digits = '٠١٢٣٤٥٦٧٨٩';
      var quotes = 0;
      for (final m in messages.values.expand((l) => l as List)) {
        expect((m['title'] as String).length, lessThan(40));
        if (m['quote'] == null) continue;
        quotes++;
        final [surah as int, ayah as int] = m['at'] as List;
        final text = (quran[surah - 1]['ayahs'][ayah - 1] as String).replaceAll('\u06E1', '\u0652');
        expect(' $text ', contains(' ${m['quote']} '));
        expect(m['ref'], endsWith(' ${ayah.toString().split('').map((d) => digits[int.parse(d)]).join()}'));
      }
      expect(quotes, greaterThanOrEqualTo(8));
      expect([for (final k in ['remind', 'away', 'quiz']) (messages[k] as List).length], [5, 5, 3]);
    });

    test('daily reminder first, then encouragement further and further apart', () {
      final plan = planReminders(now, const WirdPlan());
      expect(plan.map((r) => r.at.difference(DateTime(2026, 12, 2, 19)).inDays), [0, 1, 2, 3, 5, 7, 10, 14, 21, 30, 45, 60]);
      expect(plan.map((r) => r.kind), [...List.filled(3, 'remind'), ...List.filled(9, 'away')]);
      expect(planReminders(now, const WirdPlan(lastWirdDate: '2026-12-02')).first.at.day, 3, reason: 'recited today');
      expect(planReminders(now, const WirdPlan(remindHour: -1)), isEmpty);
    });

    test('quiz follows the chosen frequency, by day, and keeps its time', () {
      List<Reminder> quizzes(String freq, [DateTime? at]) =>
          planReminders(at ?? now, memorized.copyWith(quizFreq: freq, remindHour: -1));
      expect(quizzes('off'), isEmpty);
      expect(planReminders(now, const WirdPlan(remindHour: -1)), isEmpty, reason: 'nothing memorised yet');
      expect(quizzes('daily').length, 8);
      expect(quizzes('twice').length, 16);
      for (final (freq, days) in [('every2', 2), ('weekly', 7)]) {
        final list = quizzes(freq);
        for (var i = 1; i < list.length; i++) {
          expect(DateTime.utc(0, 1, list[i].at.day).difference(DateTime.utc(0, 1, list[i - 1].at.day)).inDays % days, isNonNegative);
          expect((list[i].at.difference(list[i - 1].at).inHours / 24).round(), days);
        }
        // فتح التطبيق كل يوم لا يؤجل الاختبار
        expect(quizzes(freq, now.add(const Duration(minutes: 30))).first.at, list.first.at);
      }
      for (final r in quizzes('twice')) {
        expect(r.at.hour, inInclusiveRange(10, 19));
      }
    });

    test('settings travel with the account; bad values fall back', () {
      final cloud = planToCloud(const WirdPlan(remindHour: 22, quizFreq: 'weekly'));
      final back = planFromCloud(cloud, const WirdPlan());
      expect((back.remindHour, back.quizFreq), (22, 'weekly'));
      final safe = planFromCloud({
        ...cloud,
        'settings': {'remindHour': 99, 'quizFreq': 'x'},
      }, const WirdPlan());
      expect((safe.remindHour, safe.quizFreq), (19, 'daily'));
      final local = WirdPlan.fromMap(const WirdPlan(remindHour: -1, quizFreq: 'off').toMap());
      expect((local.remindHour, local.quizFreq), (-1, 'off'));
    });

    test('quiz due: chosen hour, once, not before it', () {
      final p = memorized.copyWith(quizFreq: 'twice', quizHour: 9, quizHour2: 21);
      DateTime at(int h, [int d = 10]) => DateTime(2026, 12, d, h);
      expect(quizDue(at(8), p, null), isFalse);
      expect(quizDue(at(9), p, null), isTrue);
      expect(quizDue(at(20), p, at(10)), isFalse);
      expect(quizDue(at(21), p, at(10)), isTrue);
      expect(quizDue(at(7, 11), p, at(10)), isTrue, reason: 'missed last night');
      expect(quizDue(at(22), const WirdPlan(), null), isFalse);
      expect(quizDue(at(22), p.copyWith(quizFreq: 'off'), at(1)), isFalse);
      final times = planReminders(at(8), p.copyWith(remindHour: -1)).take(2).map((r) => r.at.hour);
      expect(times, [9, 21]);
      final back = planFromCloud(planToCloud(p), const WirdPlan());
      expect((back.quizHour, back.quizHour2), (9, 21));
      expect(WirdPlan.fromMap({...p.toMap(), 'quizHour': 99}).quizHour, -1);
    });

    test('quiz shows the two ayahs before it', () async {
      final v = await QuizSource.pick([8 + 254, 8 + 255], Random(1)); // البقرة ٢٥٥ و٢٥٦
      final first = v.wird.globalAyahNumbers.first;
      expect((v.source as QuizSource).before!.globalAyahNumbers, [first - 2, first - 1]);
      expect(((await QuizSource.pick([9], Random(1))).source as QuizSource).before!.globalAyahNumbers, [8]);
      expect(((await QuizSource.pick([8], Random(1))).source as QuizSource).before, isNull);
    });

    testWidgets('quiz picks only memorised ayahs, all of them sooner or later', (t) async {
      final known = [...List.generate(12, (i) => 300 + i), 6222, 6223, 6224, 6225];
      final seen = <int>{};
      await t.runAsync(() async {
        for (var i = 0; i < 80; i++) {
          final v = await QuizSource.pick(known, Random(i));
          expect((v.isQuiz, v.hasNext, v.hasPrev), (true, false, false));
          expect(known, containsAll(v.wird.globalAyahNumbers));
          seen.addAll(v.wird.globalAyahNumbers);
        }
        for (var i = 0; i < 20; i++) {
          expect((await QuizSource.pick(known, Random(i), avoid: 6222)).wird.globalAyahNumbers.first, isNot(6222));
        }
      });
      expect(seen, known.toSet());
    });

    testWidgets('quiz button, notification tap, and settings reach the phone', (t) async {
      final calls = <MethodCall>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sanad/reminders'), (c) async {
        calls.add(c);
        return c.method == 'allowed' ? true : null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sanad/reminders'), null));
      await _boot(t, const WirdPlan(), [112]);
      List set() => jsonDecode(calls.lastWhere((c) => c.method == 'set').arguments as String) as List;
      expect(set(), isNotEmpty);
      expect(set().every((m) => m['uri'] == 'sanad://recite'), isTrue, reason: 'no quiz before memorising');

      await t.tap(find.text('التسميع'));
      await _settle(t);
      await t.tap(find.text('ابدأ اختبار مفاجئ من محفوظك'));
      await _settle(t);
      expect(find.textContaining('سمّع ورد واحد الأول'), findsOneWidget);

      await t.runAsync(() => t.widget<RecitationScreen>(find.byType(RecitationScreen)).onCompleted());
      await _settle(t);
      expect(set().any((m) => m['uri'] == 'sanad://quiz'), isTrue);

      await t.tap(find.text('الإعدادات'));
      await _settle(t);
      await t.tap(find.text('كل يوم'));
      await _settle(t);
      await t.tap(find.text('من غير اختبار مفاجئ').last);
      await _settle(t);
      expect(set().any((m) => m['uri'] == 'sanad://quiz'), isFalse);
      expect(SyncService.instance.loadPlan().quizFreq, 'off');
      await t.ensureVisible(find.text('ابعتلي إشعار تجربة دلوقتي'));
      await t.tap(find.text('ابعتلي إشعار تجربة دلوقتي'));
      await _settle(t);
      expect(calls.last.method, 'show');
    });
  });
}
