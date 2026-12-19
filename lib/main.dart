import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'screens/home_screen.dart';
import 'screens/recitation_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/settings_screen.dart';
import 'services/sync_service.dart';
import 'services/quran_api_service.dart';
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
    Future.delayed(const Duration(milliseconds: 1600), () {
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
              child: Image.asset(
                'assets/images/sanad_mascot.png',
                width: 118,
                height: 118,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'سند',
              style: TextStyle(
                color: Color(0xFF1B5E4A),
                fontSize: 38,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'المصحف كامل · حفص عن عاصم',
              style: TextStyle(
                color: Color(0xFF9C7B37),
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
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
  List<FourLineWird> _chunks = [WirdRepository.fallbackIkhlas];
  int _chunkIdx = 0;
  int _shortOrderIdx = 0;
  int _currentSurah = 112;
  int _juzCursor = 30;
  int _ayahsMemorized = 0;
  int _surahsCompleted = 0;

  @override
  void initState() {
    super.initState();
    _plan = SyncService.instance.loadPlan();
    _currentSurah = _plan.startSurah;
    _juzCursor = _plan.startJuz;
    _loadCurrentSource();
  }

  FourLineWird get _currentWird =>
      _chunks.isNotEmpty ? _chunks[_chunkIdx.clamp(0, _chunks.length - 1)] : WirdRepository.fallbackIkhlas;

  Future<void> _loadCurrentSource() async {
    setState(() => _loading = true);
    try {
      if (_plan.mode == StartMode.juz) {
        _chunks = await QuranApiService.instance.fetchJuzChunks(_juzCursor);
      } else if (_plan.mode == StartMode.shortSurahs) {
        final sNum = QuranApiService.shortSurahOrder[_shortOrderIdx % QuranApiService.shortSurahOrder.length];
        _currentSurah = sNum;
        _chunks = await QuranApiService.instance.fetchSurahChunks(sNum);
      } else {
        _chunks = await QuranApiService.instance.fetchSurahChunks(_currentSurah);
      }
      if (_chunkIdx >= _chunks.length) _chunkIdx = 0;
      await SyncService.instance.pushWirdToHomeWidget(_currentWird);
    } catch (_) {
      _chunks = [WirdRepository.fallbackIkhlas];
      _chunkIdx = 0;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onPlanChanged(WirdPlan updated) async {
    setState(() {
      _plan = updated;
      _chunkIdx = 0;
      _shortOrderIdx = 0;
      _currentSurah = updated.startSurah;
      _juzCursor = updated.startJuz;
    });
    await SyncService.instance.savePlan(_plan);
    await _loadCurrentSource();
  }

  Future<void> _markMemorizedAndAdvance() async {
    final addedAyahs = _currentWird.globalAyahCount;
    setState(() {
      _ayahsMemorized += addedAyahs;
      _plan = _plan.copyWith(totalCompletedLines: _plan.totalCompletedLines + 4);
    });
    if (_chunkIdx + 1 < _chunks.length) {
      setState(() => _chunkIdx += 1);
      await SyncService.instance.savePlan(_plan);
      await SyncService.instance.pushWirdToHomeWidget(_currentWird);
      return;
    }
    setState(() {
      _surahsCompleted += 1;
      _chunkIdx = 0;
      if (_plan.mode == StartMode.shortSurahs) {
        _shortOrderIdx = (_shortOrderIdx + 1) % QuranApiService.shortSurahOrder.length;
      } else if (_plan.mode == StartMode.juz) {
        _juzCursor = _juzCursor >= 30 ? 1 : _juzCursor + 1;
      } else {
        _currentSurah = _currentSurah >= 114 ? 1 : _currentSurah + 1;
      }
    });
    await SyncService.instance.savePlan(_plan);
    await _loadCurrentSource();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        plan: _plan,
        wird: _currentWird,
        loading: _loading,
        chunkNumber: _chunkIdx + 1,
        totalChunks: _chunks.length,
        onMarkMemorized: _markMemorizedAndAdvance,
        onOpenRecitation: () => setState(() => _tab = 1),
      ),
      RecitationScreen(
        wird: _currentWird,
        onCompleted: () async {
          await _markMemorizedAndAdvance();
          if (mounted) setState(() => _tab = 0);
        },
      ),
      InsightsScreen(
        ayahsMemorized: _ayahsMemorized,
        surahsCompleted: _surahsCompleted,
        linesCompleted: _plan.totalCompletedLines,
        streakDays: _plan.totalCompletedLines > 0 ? 1 : 0,
        monthAyahs: _ayahsMemorized,
        sharesCount: 0,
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
              child: Image.asset('assets/images/sanad_mascot.png', width: 38, height: 38, fit: BoxFit.cover),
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
          NavigationDestination(icon: Icon(Icons.widgets_outlined), selectedIcon: Icon(Icons.widgets, color: Color(0xFF1B5E4A)), label: 'الورد'),
          NavigationDestination(icon: Icon(Icons.mic_none), selectedIcon: Icon(Icons.mic, color: Color(0xFF1B5E4A)), label: 'التسميع'),
          NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights, color: Color(0xFF1B5E4A)), label: 'تقاريري'),
          NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune, color: Color(0xFF1B5E4A)), label: 'الإعدادات'),
        ],
      ),
    );
  }
}
