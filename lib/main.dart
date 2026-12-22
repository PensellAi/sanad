import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:home_widget/home_widget.dart';
import 'screens/home_screen.dart';
import 'screens/recitation_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/leaderboard_screen.dart';
import 'screens/settings_screen.dart';
import 'services/sync_service.dart';
import 'services/quran_api_service.dart';
import 'services/audio_service.dart';
import 'models/wird_plan.dart';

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

class _SanadShellState extends State<SanadShell> {
  int _tab = 0;
  bool _loading = false;
  late WirdPlan _plan;
  List<DailyWird> _chunks = [WirdRepository.fallbackIkhlas];
  int _viewChunkIdx = 0;

  @override
  void initState() {
    super.initState();
    _plan = SyncService.instance.loadPlan();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (_plan.lastDailyOpenDate != today) {
      _plan = _plan.copyWith(
        lastDailyOpenDate: today,
        monthlyPoints: _plan.monthlyPoints + 1,
      );
      SyncService.instance.savePlan(_plan);
    }
    _loadCurrentSource();
    _handleWidgetLaunchUri();
  }

  Future<void> _handleWidgetLaunchUri() async {
    try {
      final uri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (uri != null) {
        if (uri.host == 'recite') {
          setState(() => _tab = 1);
        } else if (uri.host == 'play') {
          final list = _plan.audioMode == AudioMode.playMemorized && _plan.memorizedGlobalAyahs.isNotEmpty
              ? _plan.memorizedGlobalAyahs
              : _currentWird.globalAyahNumbers;
          await SanadAudioService.instance.togglePlayAyahs(list, loop: true);
        }
      }
    } catch (_) {}
  }

  DailyWird get _currentWird {
    if (_chunks.isEmpty) return WirdRepository.fallbackIkhlas;
    return _chunks[_viewChunkIdx.clamp(0, _chunks.length - 1)];
  }

  DailyWird get _bookmarkedWird {
    if (_chunks.isEmpty) return WirdRepository.fallbackIkhlas;
    return _chunks[_plan.chunkIdx.clamp(0, _chunks.length - 1)];
  }

  Future<void> _loadCurrentSource() async {
    setState(() => _loading = true);
    try {
      if (_plan.mode == StartMode.juz) {
        _chunks = await QuranApiService.instance.fetchJuzChunks(_plan.juzCursor);
      } else if (_plan.mode == StartMode.shortSurahs) {
        final sNum = QuranApiService.shortSurahOrder[_plan.shortOrderIdx % QuranApiService.shortSurahOrder.length];
        _plan = _plan.copyWith(currentSurah: sNum);
        _chunks = await QuranApiService.instance.fetchSurahChunks(sNum);
      } else {
        _chunks = await QuranApiService.instance.fetchSurahChunks(_plan.currentSurah);
      }
      if (_plan.chunkIdx >= _chunks.length) {
        _plan = _plan.copyWith(chunkIdx: 0);
      }
      _viewChunkIdx = _plan.chunkIdx;
      await SyncService.instance.savePlan(_plan);
      await SyncService.instance.pushWirdToHomeWidget(_bookmarkedWird);
    } catch (_) {
      _chunks = [WirdRepository.fallbackIkhlas];
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onPlanChanged(WirdPlan updated) async {
    setState(() => _plan = updated);
    await SyncService.instance.savePlan(_plan);
    await _loadCurrentSource();
  }

  /// لا يُستدعى إلا بعد إتمام التسميع الفعلي!
  Future<void> _onRecitationCompleted() async {
    final addedGlobals = _currentWird.globalAyahNumbers;
    final mergedMem = <int>{..._plan.memorizedGlobalAyahs, ...addedGlobals}.toList()..sort();

    if (_plan.chunkIdx + 1 < _chunks.length) {
      _plan = _plan.copyWith(
        chunkIdx: _plan.chunkIdx + 1,
        totalCompletedAyahs: mergedMem.length,
        memorizedGlobalAyahs: mergedMem,
        monthlyPoints: _plan.monthlyPoints + 1,
      );
      _viewChunkIdx = _plan.chunkIdx;
      await SyncService.instance.savePlan(_plan);
      await SyncService.instance.pushWirdToHomeWidget(_bookmarkedWird);
      if (mounted) setState(() => _tab = 0);
      return;
    }

    // انتقل للسورة / الجزء التالي بالترتيب بدون العودة للأول!
    int nextShort = _plan.shortOrderIdx;
    int nextJuz = _plan.juzCursor;
    int nextSurah = _plan.currentSurah;

    if (_plan.mode == StartMode.shortSurahs) {
      nextShort = _plan.shortOrderIdx + 1;
      if (nextShort >= QuranApiService.shortSurahOrder.length) {
        nextShort = QuranApiService.shortSurahOrder.length - 1;
      }
    } else if (_plan.mode == StartMode.juz) {
      nextJuz = _plan.juzCursor >= 30 ? 30 : _plan.juzCursor + 1;
    } else {
      nextSurah = _plan.currentSurah >= 114 ? 114 : _plan.currentSurah + 1;
    }

    _plan = _plan.copyWith(
      shortOrderIdx: nextShort,
      juzCursor: nextJuz,
      currentSurah: nextSurah,
      chunkIdx: 0,
      totalCompletedAyahs: mergedMem.length,
      memorizedGlobalAyahs: mergedMem,
      monthlyPoints: _plan.monthlyPoints + 1,
    );
    await SyncService.instance.savePlan(_plan);
    await _loadCurrentSource();
    if (mounted) setState(() => _tab = 0);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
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
      ),
      RecitationScreen(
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
        surahsCompleted: _plan.shortOrderIdx,
        linesCompleted: _plan.memorizedGlobalAyahs.length * 2,
        streakDays: _plan.memorizedGlobalAyahs.isNotEmpty ? 1 : 0,
        monthAyahs: _plan.memorizedGlobalAyahs.length,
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
