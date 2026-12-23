import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:home_widget/home_widget.dart';
import 'screens/home_screen.dart';
import 'screens/recitation_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/leaderboard_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/load_error_view.dart';
import 'services/sync_service.dart';
import 'services/quran_api_service.dart';
import 'models/widget_theme.dart';
import 'models/wird_plan.dart';
import 'models/quran_meta.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
  } catch (_) {}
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
    _plan = SyncService.instance.loadPlan();
    _registerDailyOpen();
    _loadCurrentSource();
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_onWidgetUri, onError: (_) {});
    _widgetClicks = HomeWidget.widgetClicked.listen(_onWidgetUri, onError: (_) {});
  }

  @override
  void dispose() {
    _widgetClicks?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(_registerDailyOpen);
  }

  void _registerDailyOpen() {
    final opened = _plan.openedOn(DateTime.now());
    if (identical(opened, _plan)) return;
    final previous = _plan;
    _plan = opened;
    SyncService.instance.savePlan(_plan);
    _announceNewTheme(previous);
    if (_chunks.isNotEmpty) SyncService.instance.pushWirdToHomeWidget(_bookmarkedWird, _plan.widgetTheme);
  }

  void _announceNewTheme(WirdPlan previous) {
    final theme = _plan.unlockedTheme;
    if (theme.index <= previous.unlockedTheme.index) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('مبارك! وصلت ${theme.requiredPoints} نقطة واتفتحلك شكل «${theme.label}»')),
      );
    });
  }

  Future<void> _onPickTheme(WidgetTheme theme) async {
    setState(() => _plan = _plan.copyWith(widgetTheme: theme));
    await SyncService.instance.savePlan(_plan);
    if (_chunks.isNotEmpty) await SyncService.instance.pushWirdToHomeWidget(_bookmarkedWird, theme);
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
    await SyncService.instance.savePlan(_plan);
    await SyncService.instance.pushWirdToHomeWidget(_bookmarkedWird, _plan.widgetTheme);
  }

  Future<void> _onPlanChanged(WirdPlan updated) async {
    setState(() => _plan = updated);
    await SyncService.instance.savePlan(_plan);
    await _loadCurrentSource();
  }

  /// لا يُستدعى إلا بعد إتمام التسميع الفعلي!
  Future<void> _onRecitationCompleted() async {
    if (_completing || _loading || _chunks.isEmpty) return;
    _completing = true;
    try {
      final wasBookmark = _viewChunkIdx == _plan.chunkIdx;
      final previous = _plan;
      _plan = _plan.withRecited(_currentWird.globalAyahNumbers, DateTime.now());
      _announceNewTheme(previous);

      // مراجعة ورد قديم أو معاينة ورد قادم لا تحرّك علامة الحفظ.
      if (!wasBookmark || _plan.chunkIdx + 1 < _chunks.length) {
        if (wasBookmark) _plan = _plan.copyWith(chunkIdx: _plan.chunkIdx + 1);
        setState(() {
          _viewChunkIdx = _plan.chunkIdx;
          _tab = 0;
        });
        await SyncService.instance.savePlan(_plan);
        await SyncService.instance.pushWirdToHomeWidget(_bookmarkedWird, _plan.widgetTheme);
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
      await SyncService.instance.savePlan(_plan);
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
        username: _plan.username,
        refCode: _plan.refCode,
        myMonthlyPoints: _plan.monthlyPoints,
        myCompletedWirds: _plan.memorizedGlobalAyahs.length,
        myVerifiedReferrals: _plan.verifiedReferrals,
        onUpdateUsername: (name) async {
          setState(() => _plan = _plan.copyWith(username: name));
          await SyncService.instance.savePlan(_plan);
        },
      ),
      InsightsScreen(
        ayahsMemorized: _plan.memorizedGlobalAyahs.length,
        surahsCompleted: countCompletedSurahs(_plan.memorizedGlobalAyahs),
        linesCompleted: _plan.memorizedGlobalAyahs.length * 2,
        streakDays: _plan.currentStreak(DateTime.now()),
        monthAyahs: _plan.monthAyahs,
        sharesCount: _plan.verifiedReferrals,
      ),
      SettingsScreen(
        plan: _plan,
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
