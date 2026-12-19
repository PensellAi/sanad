import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'screens/home_screen.dart';
import 'screens/recitation_screen.dart';
import 'screens/settings_screen.dart';
import 'services/sync_service.dart';
import 'models/wird_plan.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // يتم تفعيل Firebase تلقائياً بعد إضافة ملف google-services.json / firebase_options.dart
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // يعمل التطبيق محلياً بالكامل إلى حين ربط مشروع Firebase
  }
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
      home: const SanadShell(),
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
  late WirdPlan _plan;
  late FourLineWird _currentWird;

  @override
  void initState() {
    super.initState();
    _plan = SyncService.instance.loadPlan();
    _currentWird = WirdRepository.getWirdForPlan(_plan);
    SyncService.instance.pushWirdToHomeWidget(_currentWird);
  }

  Future<void> _onPlanChanged(WirdPlan updated) async {
    setState(() {
      _plan = updated;
      _currentWird = WirdRepository.getWirdForPlan(_plan);
    });
    await SyncService.instance.savePlan(_plan);
    await SyncService.instance.pushWirdToHomeWidget(_currentWird);
  }

  Future<void> _markMemorizedAndAdvance() async {
    final nextPlan = _plan.copyWith(
      stepIndex: _plan.stepIndex + 1,
      totalCompletedLines: _plan.totalCompletedLines + 4,
    );
    await _onPlanChanged(nextPlan);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        plan: _plan,
        wird: _currentWird,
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
      SettingsScreen(
        plan: _plan,
        onSavePlan: _onPlanChanged,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFFAF7F0),
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'سند',
              style: TextStyle(
                color: Color(0xFF1B5E4A),
                fontWeight: FontWeight.w800,
                fontSize: 22,
              ),
            ),
            Text(
              'رواية حفص عن عاصم · ٤ سطور يومياً بالترتيب',
              style: TextStyle(
                color: Color(0xFF5F7069),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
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
          NavigationDestination(
            icon: Icon(Icons.widgets_outlined),
            selectedIcon: Icon(Icons.widgets, color: Color(0xFF1B5E4A)),
            label: 'الودجت',
          ),
          NavigationDestination(
            icon: Icon(Icons.mic_none),
            selectedIcon: Icon(Icons.mic, color: Color(0xFF1B5E4A)),
            label: 'التسميع',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune, color: Color(0xFF1B5E4A)),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}
