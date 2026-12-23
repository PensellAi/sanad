import 'dart:async';
import 'dart:math' show max;
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:home_widget/home_widget.dart';
import 'screens/home_screen.dart';
import 'screens/recitation_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/leaderboard_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/load_error_view.dart';
import 'services/cloud_service.dart';
import 'services/leaderboard_service.dart';
import 'services/sync_service.dart';
import 'services/quran_api_service.dart';
import 'models/widget_theme.dart';
import 'models/wird_plan.dart';
import 'models/cloud_progress.dart';
import 'models/quran_meta.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await CloudService.instance.init();
  await SyncService.instance.init();
  runApp(const SanadApp());
}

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
    return Scaffold(
      backgroundColor: const Color(0xFFFAF7F0),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Image.asset('assets/images/sanad_mascot.png', width: 108, height: 108, fit: BoxFit.cover),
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
  int _viewChunkIdx = 0;
  StreamSubscription<Uri?>? _widgetClicks;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _plan = _sync.loadPlan();
    _guestDailyOpen();
    _loadCurrentSource();
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_onWidgetUri, onError: (_) {});
    _widgetClicks = HomeWidget.widgetClicked.listen(_onWidgetUri, onError: (_) {});
    _userChanges = _cloud.userChanges.listen(_onUser);
  }

  @override
  void dispose() {
    _widgetClicks?.cancel();
    _userChanges?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    setState(_guestDailyOpen);
    // التقدم ممكن يكون اتغير من الموقع. لا نقاطع تسميعاً مفتوحاً.
    final uid = _sync.ownerUid;
    if (uid.isNotEmpty && _tab != 1 && DateTime.now().difference(_lastPull).inMinutes >= 5) _pull(uid, ++_authSeq);
  }

  // ===== الحساب والمزامنة (نفس ترتيب switchOwner / pullFromFirestore في index.html) =====
  final _sync = SyncService.instance;
  final _cloud = CloudService.instance;
  StreamSubscription<User?>? _userChanges;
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
    try {
      if (_plan.cloudSyncEnabled) {
        final doc = await _cloud.fetchProfile(uid);
        if (stale()) return;
        if (doc == null) {
          await _cloud.createProfile(uid, _plan);
          if (stale()) return;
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
          } else if (!(_sync.dirty && !_sync.provisional && device >= saved)) {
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
      if (_sync.dirty) unawaited(_push());
      setState(() {});
      if (_plan.mode != before.mode || _plan.currentSurah != before.currentSurah || _plan.juzCursor != before.juzCursor ||
          _plan.shortOrderIdx != before.shortOrderIdx || _plan.chunkIdx != before.chunkIdx || _plan.widgetTheme != before.widgetTheme) {
        await _loadCurrentSource();
      }
    } catch (e) {
      debugPrint('sanad: cloud load failed: $e');
      return;
    }
    await _cloudStep(uid, seq, () async {
      final code = await _cloud.registerRefCode(uid, _plan.refCode);
      if (seq == _authSeq && code != _plan.refCode) {
        _plan = _plan.copyWith(refCode: code);
        await _persist();
      }
    });
    await _cloudStep(uid, seq, () => _countPoints(uid, () => _cloud.recordDailyOpen(uid, _publicName)));
    await _cloudStep(uid, seq, () => _countPoints(uid, () => _cloud.settleReferrals(uid)));
  }

  Future<void> _cloudStep(String uid, int seq, Future<void> Function() step) async {
    if (!mounted || seq != _authSeq) return;
    try {
      await step();
    } catch (e) {
      debugPrint('sanad: cloud step failed: $e');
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
      unawaited(_sync.pushWirdToHomeWidget(_bookmarkedWird, _plan.widgetTheme));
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
    unawaited(_push());
  }

  Future<void> _push() async {
    final uid = _sync.ownerUid, rev = _saveRev;
    if (uid.isEmpty || uid != _syncUid || !_plan.cloudSyncEnabled) return;
    try {
      await _cloud.pushProfile(uid, _plan);
      if (rev == _saveRev && uid == _sync.ownerUid) await _sync.setDirty(false);
    } catch (e) {
      debugPrint('sanad: progress sync failed: $e');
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
    if (_chunks.isNotEmpty) _sync.pushWirdToHomeWidget(_bookmarkedWird, _plan.widgetTheme);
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
    if (_chunks.isNotEmpty) await _sync.pushWirdToHomeWidget(_bookmarkedWird, theme);
  }

  void _onWidgetUri(Uri? uri) {
    if (mounted && uri?.host == 'recite') setState(() => _tab = 1);
  }

  DailyWird get _currentWird {
    if (_chunks.isEmpty) return WirdRepository.fallbackIkhlas;
    return _chunks[_viewChunkIdx.clamp(0, _chunks.length - 1)];
  }

  DailyWird get _bookmarkedWird {
    if (_chunks.isEmpty) return WirdRepository.fallbackIkhlas;
    return _chunks[_plan.chunkIdx.clamp(0, _chunks.length - 1)];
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

  Future<void> _loadCurrentSource() async {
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
    setState(() {
      _loading = false;
      _chunks = chunks;
      if (chunks.isNotEmpty && _plan.chunkIdx >= chunks.length) _plan = _plan.copyWith(chunkIdx: 0);
      _viewChunkIdx = _plan.chunkIdx;
    });
    if (chunks.isEmpty) return;
    await _sync.savePlan(_plan);
    await _sync.pushWirdToHomeWidget(_bookmarkedWird, _plan.widgetTheme);
  }

  Future<void> _onPlanChanged(WirdPlan updated) async {
    setState(() => _plan = updated);
    await _persist();
    await _loadCurrentSource();
  }

  /// لا يُستدعى إلا بعد إتمام التسميع الفعلي!
  Future<void> _onRecitationCompleted() async {
    if (_completing || _loading || _chunks.isEmpty) return;
    _completing = true;
    try {
      final wasBookmark = _viewChunkIdx == _plan.chunkIdx;
      final previous = _plan;
      final lastOfSurah =
          _viewChunkIdx + 1 >= _chunks.length || _chunks[_viewChunkIdx + 1].surahNumber != _currentWird.surahNumber;
      _plan = _plan.withRecited(_currentWird.globalAyahNumbers, DateTime.now(), guest: _isGuest, surahFinished: lastOfSurah);
      _announceNewTheme(previous);
      final uid = _syncUid;
      if (uid.isNotEmpty) {
        unawaited(_cloudStep(uid, _authSeq, () => _countPoints(uid, () => _cloud.recordWird(uid, _publicName))));
      }

      // مراجعة ورد قديم أو معاينة ورد قادم لا تحرّك علامة الحفظ.
      if (!wasBookmark || _plan.chunkIdx + 1 < _chunks.length) {
        if (wasBookmark) _plan = _plan.copyWith(chunkIdx: _plan.chunkIdx + 1);
        setState(() {
          _viewChunkIdx = _plan.chunkIdx;
          _tab = 0;
        });
        await _persist();
        await _sync.pushWirdToHomeWidget(_bookmarkedWird, _plan.widgetTheme);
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

  @override
  Widget build(BuildContext context) {
    final unavailable = LoadErrorView(loading: _loading, onRetry: _loadCurrentSource);
    final pages = [
      _chunks.isEmpty ? unavailable : HomeScreen(
        plan: _plan,
        wird: _currentWird,
        loading: _loading,
        isBookmarkedWird: _viewChunkIdx == _plan.chunkIdx,
        isMemorizedWird: _currentWird.globalAyahNumbers.every((id) => _plan.memorizedGlobalAyahs.contains(id)),
        canGoPrev: _viewChunkIdx > 0,
        canGoNext: _viewChunkIdx + 1 < _chunks.length,
        onPrev: () => setState(() => _viewChunkIdx = (_viewChunkIdx - 1).clamp(0, _chunks.length - 1)),
        onNext: () => setState(() => _viewChunkIdx = (_viewChunkIdx + 1).clamp(0, _chunks.length - 1)),
        onReturnToBookmark: () => setState(() => _viewChunkIdx = _plan.chunkIdx),
        onOpenRecitation: () => setState(() => _tab = 1),
        onPickTheme: _onPickTheme,
      ),
      _chunks.isEmpty ? unavailable : RecitationScreen(
        wird: _currentWird,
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
        ayahsMemorized: _plan.totalCompletedAyahs,
        surahsCompleted: max(countCompletedSurahs(_plan.memorizedGlobalAyahs), (_plan.sharedStats['surahsCompleted'] as num?)?.toInt() ?? 0),
        linesCompleted: _plan.totalCompletedAyahs * 2,
        streakDays: _plan.currentStreak(DateTime.now()),
        monthAyahs: _plan.monthAyahs,
        sharesCount: _plan.verifiedReferrals,
      ),
      SettingsScreen(
        plan: _plan,
        signedIn: !_isGuest,
        onSavePlan: _onPlanChanged,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFFAF7F0),
        elevation: 0,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset('assets/images/sanad_mascot.png', width: 36, height: 36, fit: BoxFit.cover),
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
      body: pages[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFE8F2EE),
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.widgets_outlined), selectedIcon: Icon(Icons.widgets, color: Color(0xFF1B5E4A)), label: 'ورد اليوم'),
          NavigationDestination(icon: Icon(Icons.mic_none), selectedIcon: Icon(Icons.mic, color: Color(0xFF1B5E4A)), label: 'التسميع'),
          NavigationDestination(icon: Icon(Icons.emoji_events_outlined), selectedIcon: Icon(Icons.emoji_events, color: Color(0xFF1B5E4A)), label: 'الترتيب'),
          NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights, color: Color(0xFF1B5E4A)), label: 'تقاريري'),
          NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune, color: Color(0xFF1B5E4A)), label: 'الإعدادات'),
        ],
      ),
    );
  }
}
