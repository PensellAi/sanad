import 'dart:async';
import 'dart:math' show Random;
import 'package:firebase_auth/firebase_auth.dart' show FirebaseException, User;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:home_widget/home_widget.dart';
import 'screens/home_screen.dart';
import 'screens/invite_dialog.dart';
import 'screens/notifications_off_banner.dart';
import 'screens/recitation_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/leaderboard_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/load_error_view.dart';
import 'screens/sign_in_reminder.dart';
import 'screens/update_banner.dart';
import 'screens/wird_navigation.dart';
import 'services/audio_service.dart';
import 'services/audio_store.dart';
import 'services/cloud_service.dart';
import 'services/error_reporter.dart';
import 'services/leaderboard_service.dart';
import 'services/push_service.dart';
import 'services/reminders.dart';
import 'services/sync_service.dart';
import 'services/update_service.dart';
import 'services/mushaf.dart';
import 'services/quran_api_service.dart';
import 'models/widget_theme.dart';
import 'models/wird_plan.dart';
import 'models/wird_source.dart';
import 'models/cloud_progress.dart';

Future<void> main() => runReported(() async {
      WidgetsFlutterBinding.ensureInitialized();
      await CloudService.instance.init();
      await SyncService.instance.init();
      unawaited(AudioStore.instance.init());
      unawaited(MushafFonts.instance.init());
      runApp(const SanadApp());
    });

class SanadApp extends StatelessWidget {
  const SanadApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'سند',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFFAF7F0),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B5E4A),
          primary: const Color(0xFF1B5E4A),
          secondary: const Color(0xFFC5A059),
          surface: const Color(0xFFFAF7F0),
        ),
        fontFamily: 'Cairo',
      ),
      home: const SplashGate(),
    );
  }
}

class SplashGate extends StatefulWidget {
  const SplashGate({super.key});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 550), () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const SanadShell();
    return const SplashView();
  }
}

class SplashView extends StatelessWidget {
  const SplashView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF7F0),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Image.asset('assets/images/sanad_mascot.webp', width: 108, height: 108, fit: BoxFit.cover),
            ),
            const SizedBox(height: 14),
            const Text('سند', style: TextStyle(color: Color(0xFF1B5E4A), fontSize: 36, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

class SanadShell extends StatefulWidget {
  const SanadShell({super.key});

  @override
  State<SanadShell> createState() => _SanadShellState();
}

class _SanadShellState extends State<SanadShell> with WidgetsBindingObserver {
  int _tab = 0;
  bool _loading = false;
  bool _completing = false;
  int _loadSeq = 0;
  late WirdPlan _plan;
  List<DailyWird> _chunks = const []; // فارغة = لم يُحمَّل الورد بعد أو فشل تحميله
  WirdView? _view; // ورد آخر غير ورد اليوم: سابق، تالٍ، أو اختيار المستخدم
  bool _moving = false;
  int _pendingAyah = 0; // ورد طلبه الودجت قبل اكتمال التحميل
  late bool _openingQuiz; // فات ميعاد اختبار: شاشة البداية تبقى حتى يظهر، ولا تظهر صفحات التطبيق قبله
  DateTime? _leftAt;
  bool _pendingQuiz = false; // ضغط على إشعار الاختبار قبل اكتمال التحميل
  StreamSubscription<Uri?>? _widgetClicks;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _plan = _sync.loadPlan();
    // مستخدم جديد: لا نختبره في أول ورد بميعاد فات قبل ما يبدأ
    if (_plan.memorizedGlobalAyahs.isEmpty) unawaited(_sync.setQuizSeen(DateTime.now()));
    _openingQuiz = quizDue(DateTime.now(), _plan, _sync.quizSeenAt);
    _guestDailyOpen();
    unawaited(_sync.takeInvite());
    _loadCurrentSource();
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_onWidgetUri, onError: (_) {});
    _widgetClicks = HomeWidget.widgetClicked.listen(_onWidgetUri, onError: (_) {});
    _userChanges = _cloud.userChanges.listen(_onUser);
    PushService.instance.listen(_showMessage);
    _updateReminders();
    UpdateService.instance.check();
    _retryTimer = Timer.periodic(const Duration(seconds: 30), (_) => _catchUp());
    _audio.onUnavailable = () {
      if (mounted) _toast('الصوت مش شغال. مفيش نت، والورد ده لسه ما نزلش على موبايلك');
    };
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _pushTimer?.cancel();
    _widgetClicks?.cancel();
    _userChanges?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      if (state == AppLifecycleState.paused) _leftAt = DateTime.now();
      if (_pushTimer?.isActive ?? false) unawaited(_push());
      return;
    }
    unawaited(_sync.takeInvite());
    // فتح التطبيق بعد ميعاد الاختبار. في التسميع والإعدادات قد يكون راجعاً من إذن أو تسجيل دخول، فلا نقاطعه
    final away = _leftAt == null ? Duration.zero : DateTime.now().difference(_leftAt!);
    if (_leftAt != null && !_loading && _chunks.isNotEmpty && !_shown.isQuiz && !_audio.isPlaying.value &&
        ((_tab != 1 && _tab != 4) || away.inMinutes >= 5) && quizDue(DateTime.now(), _plan, _sync.quizSeenAt)) {
      unawaited(_startQuiz());
    }
    _leftAt = null;
    setState(_guestDailyOpen);
    _updateReminders();
    UpdateService.instance.check();
    // التقدم ممكن يكون اتغير من الموقع. لا نقاطع تسميعاً مفتوحاً.
    final uid = _sync.ownerUid;
    if (uid.isNotEmpty && _tab != 1 && DateTime.now().difference(_lastPull).inMinutes >= 5) _pull(uid, ++_authSeq);
  }

  // ===== الحساب والمزامنة (نفس ترتيب switchOwner / pullFromFirestore في index.html) =====
  final _sync = SyncService.instance;
  final _cloud = CloudService.instance;
  StreamSubscription<User?>? _userChanges;
  Timer? _retryTimer;
  bool _pulling = false;

  /// النت رجع: نكمل ما لم يصل السيرفر أثناء انقطاعه.
  void _catchUp() {
    final uid = _sync.ownerUid;
    if (uid.isEmpty || uid != _cloud.user?.uid || _pulling) return;
    if (_syncUid == uid) {
      _sendPoints();
    } else if (_tab != 1) {
      _pull(uid, ++_authSeq); // لا نقاطع تسميعاً مفتوحاً
    }
  }

  bool _sendingPoints = false, _pointRefused = false;

  /// السيرفر يقبل دفعة كل ٣٠ ثانية، و٥٠ ورد في اليوم. ما لم يُقبل يبقى محفوظاً وينتظر دوره، ولا يضيع.
  Future<void> _sendPoints() async {
    final uid = _syncUid;
    if (uid.isEmpty || _sendingPoints) return;
    _sendingPoints = true;
    try {
      await _sendWirds(uid);
      await _sendQuiz(uid);
    } finally {
      _sendingPoints = false;
    }
    if (mounted) setState(() {});
  }

  Future<void> _sendWirds(String uid) async {
    final waiting = _sync.pendingPoints(uid);
    if (waiting == 0 || DateTime.now().isBefore(_sync.nextPointAt(uid))) return;
    var wait = const Duration(seconds: 31);
    try {
      var added = 0;
      // بعد رفض: واحدة واحدة، لأن القواعد القديمة لا تقبل أكثر
      await _countPoints(uid, () async {
        final r = await _cloud.recordWirds(uid, _publicName, _pointRefused ? 1 : waiting);
        added = r.added;
        return r.points;
      });
      _pointRefused = false;
      await _sync.setPendingPoints(uid, _sync.pendingPoints(uid) - added);
      if (added == 0) wait = _untilTomorrow();
    } catch (e) {
      if (!_refused(e)) return reportError('wird point waiting', e);
      // أول رفض: غالباً جهاز آخر سجّل نقطة الآن. رفض ثانٍ: وصل لحد اليوم.
      if (_pointRefused) wait = const Duration(minutes: 10);
      _pointRefused = true;
    }
    await _sync.setNextPointAt(uid, DateTime.now().add(wait));
  }

  DateTime _nextQuizAt = DateTime(2000);

  Future<void> _sendQuiz(String uid) async {
    if (_sync.pendingQuizzes(uid) == 0 || DateTime.now().isBefore(_nextQuizAt)) return;
    try {
      var added = 0;
      await _countPoints(uid, () async {
        final r = await _cloud.recordQuiz(uid, _publicName);
        added = r.added;
        return r.points;
      });
      await _sync.setPendingQuizzes(uid, added == 0 ? 0 : _sync.pendingQuizzes(uid) - 1);
      _nextQuizAt = DateTime.now().add(const Duration(seconds: 31));
    } catch (e) {
      if (!_refused(e)) return reportError('quiz points waiting', e);
      _nextQuizAt = DateTime.now().add(const Duration(minutes: 10));
    }
  }

  static bool _refused(Object e) => e is FirebaseException && e.code == 'permission-denied';

  static Duration _untilTomorrow() {
    final now = DateTime.now().toUtc(); // يوم السيرفر
    return DateTime.utc(now.year, now.month, now.day + 1, 0, 1).difference(now);
  }

  /// نقاط اتكسبت ولسه ما اتسجلتش على السيرفر.
  String get _pointsNote {
    final uid = _sync.ownerUid;
    if (uid.isEmpty) return '';
    final n = _sync.pendingPoints(uid) + _sync.pendingQuizzes(uid) * CloudService.quizPoints;
    if (n == 0) return '';
    return _sync.nextPointAt(uid).difference(DateTime.now()) > const Duration(minutes: 11)
        ? 'وصلت لحد النهارده (${CloudService.wirdsPerDay} ورد). ليك $n نقطة هتتسجل بكرة'
        : 'ليك $n نقطة في الطريق، بتتسجل لوحدها خلال دقايق';
  }

  String _syncUid = ''; // لا كتابة في السحابة قبل اكتمال تحميل بيانات هذا الحساب بالذات
  int _authSeq = 0;
  int _saveRev = 0;
  DateTime _lastPull = DateTime(2000);

  bool get _isGuest => _sync.ownerUid.isEmpty;

  String get _publicName {
    if (_plan.username != WirdPlan.defaultUsername) return _plan.username;
    // الاسم الأول فقط افتراضياً، لأن الترتيب ظاهر لكل المستخدمين
    final first = (_cloud.user?.displayName ?? '').trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? WirdPlan.defaultUsername : String.fromCharCodes(first.runes.take(40));
  }

  Future<void> _onUser(User? user) async {
    final uid = user?.uid ?? '', seq = ++_authSeq;
    _syncUid = '';
    unawaited(PushService.instance.syncMembership());
    if (uid != _sync.ownerUid) {
      final guest = _isGuest ? _plan : null;
      await _sync.setOwner(uid);
      var next = _sync.readPlan(uid);
      if (next == null && uid.isNotEmpty && guest != null) {
        next = guest.copyWith(cloudSyncEnabled: true);
        await _sync.setProvisional(true);
      }
      if (!mounted || seq != _authSeq) return;
      _plan = next ?? WirdPlan(refCode: WirdPlan.newRefCode());
      await _sync.savePlan(_plan);
      _updateReminders();
      await _loadCurrentSource();
      if (!mounted || seq != _authSeq) return;
    }
    if (uid.isEmpty) {
      setState(_guestDailyOpen);
    } else {
      await _pull(uid, seq);
    }
  }

  Future<void> _pull(String uid, int seq) async {
    bool stale() => !mounted || seq != _authSeq;
    final before = _plan;
    _pulling = true;
    try {
      if (_plan.cloudSyncEnabled) {
        final doc = await _cloud.fetchProfile(uid);
        if (stale()) return;
        if (doc == null) {
          final invited = await _cloud.createProfile(uid, _plan, savedCode: _sync.invite, ask: () async {
            if (stale()) return null;
            return showDialog<String>(
              context: context,
              barrierDismissible: false,
              builder: (_) => InviteDialog(check: (code) => _cloud.inviterOf(code, uid)),
            );
          });
          if (stale()) return;
          if (invited) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نوّرت سند! دعوة صاحبك اتحسبتله')));
          if (_sync.provisional) await _sync.clearGuest(); // أصبح ملك هذا الحساب، فلا يرثه حساب آخر
        } else {
          final cloud = planFromCloud(doc, _sync.provisional ? WirdPlan(audioMode: _plan.audioMode) : _plan);
          final device = _plan.totalCompletedAyahs, saved = cloud.totalCompletedAyahs;
          if (_sync.provisional && device > saved && await _askUseDevice(device, saved)) {
            if (stale()) return;
            _plan = keepDeviceProgress(_plan, cloud);
            await _sync.setDirty(true);
            await _sync.clearGuest();
          } else if (stale()) {
            return;
          } else if (_sync.dirty && !_sync.provisional) {
            _plan = mergeOffline(_plan, cloud);
          } else {
            _plan = cloud;
            await _sync.setDirty(false);
          }
        }
        await _sync.setProvisional(false);
      }
      if (stale()) return;
      _syncUid = uid;
      _lastPull = DateTime.now();
      await _sync.savePlan(_plan);
      _updateReminders();
      if (_sync.dirty) unawaited(_push());
      setState(() {});
      if (_plan.mode != before.mode || _plan.currentSurah != before.currentSurah || _plan.juzCursor != before.juzCursor ||
          _plan.reciter != before.reciter || _plan.shortOrderIdx != before.shortOrderIdx || _plan.chunkIdx != before.chunkIdx || _plan.widgetTheme != before.widgetTheme ||
          _plan.memorizedGlobalAyahs.length != before.memorizedGlobalAyahs.length) {
        await _loadCurrentSource(keepChoice: true);
      }
    } catch (e) {
      reportError('cloud load failed', e);
      return;
    } finally {
      _pulling = false;
    }
    await _cloudStep(uid, seq, () async {
      final registered = '$uid|${_plan.refCode}';
      if (_sync.registeredRefCode == registered) return;
      final code = await _cloud.registerRefCode(uid, _plan.refCode);
      await _sync.setRegisteredRefCode('$uid|$code');
      if (seq == _authSeq && code != _plan.refCode) {
        _plan = _plan.copyWith(refCode: code);
        await _persist();
      }
    });
    await _cloudStep(uid, seq, () => _countPoints(uid, () => _cloud.recordDailyOpen(uid, _publicName)));
    await _cloudStep(uid, seq, () => _countPoints(uid, () => _cloud.settleReferrals(uid)));
    if (!stale()) await _sendPoints();
  }

  Future<void> _cloudStep(String uid, int seq, Future<void> Function() step) async {
    if (!mounted || seq != _authSeq) return;
    try {
      await step();
    } catch (e) {
      reportError('cloud step failed', e);
    }
  }

  Future<void> _countPoints(String uid, Future<int?> Function() operation) async {
    final month = LeaderboardService.currentMonthKey();
    final points = await operation();
    if (points == null || !mounted || uid != _sync.ownerUid) return;
    final previous = _plan;
    _plan = _plan.withServerPoints(month, points);
    if (identical(previous, _plan)) return;
    setState(() {});
    _announceNewTheme(previous);
    if (previous.widgetTheme != _plan.widgetTheme && _chunks.isNotEmpty) {
      unawaited(_pushWidget());
    }
    await _persist();
  }

  Future<bool> _askUseDevice(int device, int saved) async =>
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('أنهي تقدم نستخدمه؟'),
          content: Text('على الجهاز $device آية محفوظة، وفي حسابك $saved آية.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('تقدم حسابي')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تقدم الجهاز')),
          ],
        ),
      ) ??
      false;

  /// كل تغيير يعمله المستخدم: يُحفظ على الجهاز فوراً، ثم في حسابه لو مسجّل.
  Future<void> _persist() async {
    _saveRev++;
    await _sync.savePlan(_plan);
    if (_isGuest) return;
    await _sync.setDirty(true);
    // إتمام الورد يحفظ مرتين متتاليتين (التقدم ثم النقاط): نجمعهما في كتابة واحدة.
    // لو أُغلق التطبيق قبلها، dirty محفوظ على الجهاز ويُرفع المرة القادمة.
    _pushTimer?.cancel();
    _pushTimer = Timer(CloudService.pushDelay, _push);
  }

  Timer? _pushTimer;

  Future<void> _push() async {
    _pushTimer?.cancel();
    final uid = _sync.ownerUid, rev = _saveRev;
    if (uid.isEmpty || uid != _syncUid || !_plan.cloudSyncEnabled) return;
    try {
      await _cloud.pushProfile(uid, _plan);
      if (rev == _saveRev && uid == _sync.ownerUid) await _sync.setDirty(false);
    } catch (e) {
      reportError('progress sync failed', e);
    }
  }

  void _guestDailyOpen() {
    if (!_isGuest) return;
    final opened = _plan.openedOn(DateTime.now());
    if (identical(opened, _plan)) return;
    final previous = _plan;
    _plan = opened;
    _sync.savePlan(_plan);
    _announceNewTheme(previous);
    unawaited(_pushWidget());
  }

  void _announceNewTheme(WirdPlan previous) {
    if (_plan.themeTier <= previous.themeTier) return;
    final theme = _plan.unlockedTheme;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('مبارك! وصلت ${theme.requiredPoints} نقطة واتفتحلك شكل «${theme.label}»')),
      );
    });
  }

  Future<void> _onPickTheme(WidgetTheme theme) async {
    setState(() => _plan = _plan.copyWith(widgetTheme: theme));
    await _persist();
    await _pushWidget();
  }

  void _onWidgetUri(Uri? uri) {
    if (!mounted) return;
    if (uri?.host == 'quiz') {
      if (_view?.isQuiz ?? false) return;
      _pendingQuiz = true;
      if (!_loading && _chunks.isNotEmpty) _startQuiz();
      return;
    }
    if (uri?.host != 'recite') return;
    _openTab(1);
    _pendingAyah = int.tryParse(uri!.queryParameters['ayah'] ?? '') ?? 0;
    if (!_loading && _chunks.isNotEmpty) _openPendingAyah();
  }

  /// الورد المعروض في الودجت لو كان غير ورد اليوم.
  Future<void> _openPendingAyah() async {
    if (_view?.isQuiz ?? false) return; // بعد الاختبار
    final ayah = _pendingAyah;
    _pendingAyah = 0;
    if (ayah == 0) return;
    for (final view in (await _around(_today)).$1) {
      if (mounted && view.wird.globalAyahNumbers.first == ayah) return _show(view);
    }
  }

  WirdView get _today => WirdView(PlanSource(_plan.mode), PlanSource.positionOf(_plan), _chunks,
      _plan.chunkIdx.clamp(0, _chunks.length - 1));
  WirdView get _shown => _view ?? _today;
  void _show(WirdView view) => setState(() => _view = view.samePlace(_today) ? null : view);

  void _toast(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// يعرض ما يرجعه [load]، ولو الصوت شغال يكمل من الورد الجديد.
  Future<bool> _open(Future<WirdView?> Function() load) async {
    if (_moving || _chunks.isEmpty) return false;
    setState(() => _moving = true);
    WirdView? next;
    try {
      next = await load();
    } catch (e) {
      reportError('wird not loaded', e);
      if (mounted) _toast('تعذّر تحميل الورد. اتأكد من الإنترنت وجرّب تاني');
    }
    if (!mounted) return false;
    setState(() => _moving = false);
    if (next == null) return false;
    _show(next);
    if (_audio.isPlaying.value) unawaited(_play());
    return true;
  }

  Future<void> _move(int dir) => _open(() => _shown.step(dir));
  Future<void> _returnToToday() => _open(() async => _today);

  Future<void> _openRange(RangesSource source, {required bool play}) async {
    if (!play) await _audio.stop();
    if (play && _tab == 1) setState(() => _tab = 0); // يسمعها والكلام ظاهر قدامه، مش في صفحة التسميع الفاضية
    if (await _open(() => WirdView.first(source)) && play && !_audio.isPlaying.value) await _play();
  }

  /// اختبار مفاجئ: جزء عشوائي من المحفوظ، من زرار التسميع أو من الإشعار.
  Future<void> _startQuiz() async {
    _pendingQuiz = false;
    _openTab(1);
    final memorized = _plan.memorizedGlobalAyahs;
    if (memorized.isEmpty) return _toast('سمّع ورد واحد الأول، وبعدها هنختبرك في اللي حفظته');
    try {
      await _audio.stop();
      if (await _open(() => QuizSource.pick(memorized, Random(), avoid: _shown.wird.globalAyahNumbers.first))) {
        await _sync.setQuizSeen(DateTime.now());
      }
    } finally {
      if (mounted && _openingQuiz) setState(() => _openingQuiz = false);
    }
  }

  /// بعد الاختبار، سمّعه أو لا: الصفحة العادية، أو الورد الذي طلبه من الودجت.
  void _leaveQuiz() {
    setState(() {
      _view = null;
      _tab = _pendingAyah == 0 ? 0 : 1;
    });
    if (_pendingAyah != 0) unawaited(_openPendingAyah());
  }

  void _updateReminders() => unawaited(ReminderService.instance.update(_plan));

  /// إعدادات تُحفظ فوراً: التذكير والاختبار والقارئ.
  Future<void> _onQuickSetting(WirdPlan updated) async {
    final newReciter = updated.reciter != _plan.reciter;
    setState(() => _plan = updated);
    _updateReminders();
    if (newReciter) await _audio.stop();
    await _persist();
    if (newReciter) await _pushWidget(); // وينزّل أوراد اليوم بالصوت الجديد
  }

  void _showMessage(String title, String body) {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('تمام'))],
      ),
    );
  }

  // ===== الصوت: يشغّل الورد المعروض، ثم ينتقل للتالي ويعرضه =====
  final _audio = SanadAudioService.instance;

  Future<void> _play() => _audio.play(_shown.wird.globalAyahNumbers, onEnd: _onWirdPlayed);

  Future<void> _toggleAudio() async {
    if (_audio.isPlaying.value) return _audio.stop();
    final memorized = _plan.memorizedGlobalAyahs;
    if (_view == null && _tab == 0 && _playMode == AudioMode.playMemorized && memorized.isNotEmpty) {
      return _openRange(RangesSource.memorized(memorized), play: true);
    }
    await _play();
  }

  Future<void> _onWirdPlayed() async {
    if (!mounted || (_view == null && _chunks.isEmpty)) return _audio.stop();
    final run = _audio.run;
    if (!_sync.repeatOne) {
      try {
        final next = await _shown.step(1, wrap: true);
        if (!mounted || run != _audio.run) return; // المستخدم أوقف أو انتقل أثناء التحميل
        _show(next!);
      } catch (_) {
        if (!mounted || run != _audio.run) return; // بدون إنترنت: نكرر نفس الورد
      }
    }
    await _play();
  }

  /// الأوراد حول [view] وموضعه بينها، لتنقل الودجت.
  Future<(List<WirdView>, int)> _around(WirdView view, {int before = 10, int after = 20}) async {
    Future<List<WirdView>> walk(int dir, int count) async {
      final out = <WirdView>[];
      try {
        for (WirdView? v = await view.step(dir); v != null && out.length < count; v = await v.step(dir)) {
          out.add(v);
        }
      } catch (_) {} // بدون إنترنت: نكتفي بما هو محفوظ على الجهاز
      return out;
    }

    final prev = await walk(-1, before), next = await walk(1, after);
    return ([...prev.reversed, view, ...next], prev.length);
  }

  Future<void> _pushWidget() async {
    if (_chunks.isEmpty) return;
    final today = _today;
    await _sync.pushWirdToHomeWidget(today.wird, _plan.widgetTheme);
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final (views, idx) = await _around(today);
    if (!mounted || _chunks.isEmpty || !today.samePlace(_today)) return;
    await _sync.pushWirdListToHomeWidget([for (final v in views) v.wird], idx);
    // ورد اليوم أولاً، ثم التالي، ثم السابق
    final ayahs = [for (final v in [...views.skip(idx), ...views.take(idx)]) ...v.wird.globalAyahNumbers];
    unawaited(MushafFonts.instance.keepReady(ayahs));
    unawaited(AudioStore.instance.keepReady(ayahs));
  }

  Future<List<DailyWird>> _fetchChunks() async {
    if (_plan.mode == StartMode.juz) return QuranApiService.instance.fetchJuzChunks(_plan.juzCursor);
    try {
      return await QuranApiService.instance.fetchSurahChunks(_plan.currentSurah);
    } catch (_) {
      // الإخلاص مرفقة مع التطبيق، ولا نستخدمها إلا لو كانت هي الورد المطلوب فعلاً.
      if (_plan.currentSurah == 112) return const [WirdRepository.fallbackIkhlas];
      rethrow;
    }
  }

  /// [keepChoice]: التقدم وصل من الحساب، فلا نقفل اختباراً أو اختياراً مفتوحاً.
  Future<void> _loadCurrentSource({bool keepChoice = false}) async {
    final seq = ++_loadSeq;
    if (_plan.mode == StartMode.shortSurahs) {
      const order = QuranApiService.shortSurahOrder;
      _plan = _plan.copyWith(currentSurah: order[_plan.shortOrderIdx % order.length]);
    }
    setState(() => _loading = true);
    List<DailyWird> chunks;
    try {
      chunks = await _fetchChunks();
    } catch (_) {
      chunks = const [];
    }
    if (!mounted || seq != _loadSeq) return;
    if (chunks.isNotEmpty && _plan.chunkIdx >= chunks.length) _plan = _plan.copyWith(chunkIdx: 0);
    final place = await _firstNew(chunks);
    if (!mounted || seq != _loadSeq) return;
    setState(() {
      _loading = false;
      _settle(place);
      if (!keepChoice || (_view?.isPlan ?? true)) _view = null;
    });
    if (chunks.isEmpty) return setState(() => _openingQuiz = false);
    if (_pendingQuiz || _openingQuiz) await _startQuiz();
    await _sync.savePlan(_plan);
    if (_pendingAyah != 0) unawaited(_openPendingAyah());
    await _pushWidget();
  }

  Future<(WirdPlan, List<DailyWird>)> _firstNew(List<DailyWird> chunks) async {
    final plan = _plan;
    try {
      return await firstNewWird(plan, chunks);
    } catch (e) {
      reportError('plan place', e);
      return (plan, chunks);
    }
  }

  /// المكان فقط: النقاط قد تتحدّث أثناء الحساب.
  void _settle((WirdPlan, List<DailyWird>) place) {
    final (at, chunks) = place;
    _chunks = chunks;
    _plan = _plan
        .copyWith(currentSurah: at.currentSurah, shortOrderIdx: at.shortOrderIdx, juzCursor: at.juzCursor, chunkIdx: at.chunkIdx)
        .withReviewing(at.reviewing);
  }

  Future<void> _onPlanChanged(WirdPlan updated) async {
    setState(() => _plan = updated);
    await _persist();
    await _loadCurrentSource();
  }

  /// لا يُستدعى إلا بعد إتمام التسميع الفعلي!
  Future<void> _onRecitationCompleted({int hints = 0}) async {
    if (_completing || _loading || _chunks.isEmpty) return;
    _completing = true;
    try {
      final view = _view, shown = _shown;
      final previous = _plan, now = DateTime.now();
      final scored = shown.isQuiz && hints < 2 && _sync.scoredQuizzes(now) < CloudService.quizzesPerDay;
      final points = !shown.isQuiz ? 1 : !scored ? 0 : hints == 0 ? CloudService.quizPoints : 1;
      final quizWon = scored && hints == 0;
      if (scored) await _sync.addScoredQuiz(now);
      final lastOfSurah = shown.isPlan &&
          (shown.idx + 1 >= shown.chunks.length || shown.chunks[shown.idx + 1].surahNumber != shown.wird.surahNumber);
      _plan = _plan.withRecited(shown.wird.globalAyahNumbers, DateTime.now(), guest: _isGuest,
          surahFinished: lastOfSurah, points: points);
      _announceNewTheme(previous);
      _updateReminders();
      final uid = _sync.ownerUid;
      if (uid.isNotEmpty) {
        if (quizWon) {
          await _sync.setPendingQuizzes(uid, _sync.pendingQuizzes(uid) + 1);
        } else if (points > 0) {
          await _sync.setPendingPoints(uid, _sync.pendingPoints(uid) + 1);
        }
        unawaited(_sendPoints());
      }

      // مراجعة ورد آخر أو اختيار المستخدم لا يحرّك علامة الحفظ: نكمل بالذي بعده في نفس الصفحة.
      if (view != null) {
        final place = await _firstNew(_chunks);
        if (!mounted) return;
        setState(() => _settle(place));
        await _persist();
        if (view.isQuiz) {
          _leaveQuiz();
          _toast(switch (points) { 0 => 'أحسنت! خلصت الاختبار', 1 => 'أحسنت! +١ نقطة. المرة الجاية من غير تلميح وتاخد ٣', _ => 'ما شاء الله! عدّيت الاختبار من غير تلميح: +٣ نقط' });
        } else if (!view.hasNext) {
          setState(() => _view = null);
          _toast('ما شاء الله! خلصت اللي اخترته، ورجعنا لورد اليوم');
        } else {
          await _move(1);
        }
        return;
      }
      if (_plan.chunkIdx + 1 < _chunks.length) {
        _plan = _plan.copyWith(chunkIdx: _plan.chunkIdx + 1);
        final place = await _firstNew(_chunks);
        if (!mounted) return;
        setState(() {
          _settle(place);
          _tab = 0;
        });
        await _persist();
        await _pushWidget();
        return;
      }

      // انتقل للسورة / الجزء التالي، وبعد آخر واحد نبدأ من أول القائمة.
      _plan = switch (_plan.mode) {
        StartMode.shortSurahs =>
          _plan.copyWith(chunkIdx: 0, shortOrderIdx: (_plan.shortOrderIdx + 1) % QuranApiService.shortSurahOrder.length),
        StartMode.juz => _plan.copyWith(chunkIdx: 0, juzCursor: _plan.juzCursor % 30 + 1),
        StartMode.surah => _plan.copyWith(chunkIdx: 0, currentSurah: _plan.currentSurah % 114 + 1),
      };
      setState(() {
        _chunks = const [];
        _tab = 0;
      });
      await _persist();
      await _loadCurrentSource();
    } finally {
      _completing = false;
    }
  }

  /// «كرّر نفس الورد» محفوظ على الجهاز لأن الودجت يستخدمه، والباقي مع الخطة.
  AudioMode get _playMode => _sync.repeatOne ? AudioMode.repeatOne : _plan.audioMode;

  Future<void> _setPlayMode(AudioMode mode) async {
    await _sync.setRepeatOne(mode == AudioMode.repeatOne);
    if (!mounted) return;
    setState(() {
      if (mode != AudioMode.repeatOne) _plan = _plan.copyWith(audioMode: mode);
    });
    await _persist();
  }

  bool _autoListen = false;

  /// التسميع من الذاكرة: يوقف الصوت. [listen]: المايك يفتح لوحده.
  void _openTab(int tab, {bool listen = false}) {
    if (tab == 1) unawaited(_audio.stop());
    setState(() {
      _tab = tab;
      _autoListen = listen;
    });
  }

  WirdNavigation get _navigation {
    final shown = _shown;
    return WirdNavigation(
      label: _view == null ? 'ورد اليوم' : shown.isPlan ? 'ورد تاني' : 'اختيارك',
      place: shown.chunks.length > 1 ? '${shown.idx + 1} / ${shown.chunks.length}' : '',
      isToday: _view == null,
      onPrev: shown.hasPrev && !_moving ? () => _move(-1) : null,
      onNext: shown.hasNext && !_moving ? () => _move(1) : null,
      onToday: _returnToToday,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_openingQuiz) return const SplashView();
    final source = _view?.source, quiz = source is QuizSource ? source : null;
    final unavailable = LoadErrorView(loading: _loading, onRetry: _loadCurrentSource);
    final pages = [
      _chunks.isEmpty ? unavailable : HomeScreen(
        plan: _plan,
        pointsNote: _pointsNote,
        wird: _shown.wird,
        loading: _loading || _moving,
        nav: _navigation,
        onTogglePlay: _toggleAudio,
        playMode: _playMode,
        onPlayMode: _setPlayMode,
        onOpenRecitation: () => _openTab(1, listen: true),
        onPickTheme: _onPickTheme,
      ),
      _chunks.isEmpty ? unavailable : RecitationScreen(
        wird: _shown.wird,
        nav: _navigation,
        theme: _plan.widgetTheme,
        loading: _moving,
        autoListen: _autoListen,
        onOpenRange: _openRange,
        onQuiz: _startQuiz,
        isQuiz: quiz != null,
        before: quiz?.before,
        quizScores: _sync.scoredQuizzes(DateTime.now()) < CloudService.quizzesPerDay,
        onLeaveQuiz: _leaveQuiz,
        onCompleted: _onRecitationCompleted,
      ),
      LeaderboardScreen(
        uid: _syncUid,
        username: _publicName,
        refCode: _plan.refCode,
        myMonthlyPoints: _isGuest ? _plan.monthlyPoints : _plan.points[LeaderboardService.currentMonthKey()] ?? 0,
        onUpdateUsername: (name) async {
          await _cloud.rename(_syncUid, name);
          if (mounted) setState(() => _plan = _plan.copyWith(username: name));
          await _persist();
        },
        onSignIn: () => setState(() => _tab = 4),
      ),
      InsightsScreen(
        signedIn: !_isGuest,
        memorized: _plan.memorizedGlobalAyahs,
        weekWirds: _plan.weekWirds(DateTime.now()),
        monthPoints: _isGuest ? _plan.guestPoints : _plan.points[LeaderboardService.currentMonthKey()] ?? 0,
        totalPoints: _plan.totalPoints,
        pointsNote: _pointsNote,
        refCode: _plan.refCode,
        streakDays: _plan.currentStreak(DateTime.now()),
        monthAyahs: _plan.monthAyahs,
        sharesCount: _plan.verifiedReferrals,
      ),
      SettingsScreen(
        plan: _plan,
        signedIn: !_isGuest,
        onSavePlan: _onPlanChanged,
        onQuickSetting: _onQuickSetting,
        playMode: _playMode,
        onPlayMode: _setPlayMode,
      ),
    ];

    if (quiz != null) { // الاختبار وحده: من غير تبويبات
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) => popped ? null : _leaveQuiz(),
        child: Scaffold(body: SafeArea(child: pages[1])),
      );
    }
    final reading = _tab < 2; // المصحف ياخد الشاشة كلها
    return PopScope( // زرار الرجوع: لورد اليوم الأول، وبعدها يقفل التطبيق
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, _) => popped ? null : _openTab(0),
      child: Scaffold(
      appBar: reading ? null : AppBar(
        backgroundColor: const Color(0xFFFAF7F0),
        elevation: 0,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset('assets/images/sanad_mascot.webp', width: 36, height: 36, fit: BoxFit.cover),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('سند', style: TextStyle(color: Color(0xFF1B5E4A), fontWeight: FontWeight.w800, fontSize: 20)),
                Text('المصحف كامل · حفص عن عاصم', style: TextStyle(color: Color(0xFF5F7069), fontSize: 10.5, fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
      ),
      body: SafeArea(top: reading, bottom: false, child: Column(children: [
        if (_tab == 0) const UpdateBanner(),
        if (_tab == 0 && _isGuest && _plan.totalCompletedAyahs > 0) SignInReminder(onSignIn: () => setState(() => _tab = 4)),
        if (_tab == 0 && _plan.totalCompletedAyahs > 0 && !(_isGuest && _sync.signInReminderDue) && // تنبيه واحد في المرة
            (_plan.remindHour >= 0 || _plan.quizFreq != 'off')) const NotificationsOffBanner(),
        Expanded(child: pages[_tab]),
      ])),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFE8F2EE),
        onDestinationSelected: _openTab,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.widgets_outlined), selectedIcon: Icon(Icons.widgets, color: Color(0xFF1B5E4A)), label: 'ورد اليوم'),
          NavigationDestination(icon: Icon(Icons.mic_none), selectedIcon: Icon(Icons.mic, color: Color(0xFF1B5E4A)), label: 'التسميع'),
          NavigationDestination(icon: Icon(Icons.emoji_events_outlined), selectedIcon: Icon(Icons.emoji_events, color: Color(0xFF1B5E4A)), label: 'الترتيب'),
          NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights, color: Color(0xFF1B5E4A)), label: 'تقاريري'),
          NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune, color: Color(0xFF1B5E4A)), label: 'الإعدادات'),
        ],
      ),
    ));
  }
}
