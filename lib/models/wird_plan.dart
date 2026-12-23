import 'widget_theme.dart';

enum StartMode {
  shortSurahs,
  juz,
  surah,
}

enum AudioMode {
  repeatWird,       // تكرار ورد اليوم
  playMemorized,    // تشغيل كل ما تم حفظه
}

class WirdPlan {
  final StartMode mode;
  final int startJuz;
  final int startSurah;
  final int currentSurah;
  final int shortOrderIdx;
  final int chunkIdx;
  final int juzCursor;
  final int totalCompletedAyahs;
  final List<int> memorizedGlobalAyahs;
  final AudioMode audioMode;
  final bool cloudSyncEnabled;
  final String username;
  final String refCode;
  final int monthlyPoints;
  final int verifiedReferrals;
  final String lastDailyOpenDate;
  final String statsMonth; // الشهر الذي تخصه monthlyPoints و monthAyahs (yyyy-MM)
  final int monthAyahs;
  final int streakDays;
  final String lastWirdDate;
  final int totalPoints; // إجمالي النقاط عبر كل الشهور: يفتح أشكال الودجت ولا يُصفَّر
  final WidgetTheme widgetTheme;

  const WirdPlan({
    this.mode = StartMode.shortSurahs,
    this.startJuz = 30,
    this.startSurah = 112,
    this.currentSurah = 112,
    this.shortOrderIdx = 0,
    this.chunkIdx = 0,
    this.juzCursor = 30,
    this.totalCompletedAyahs = 0,
    this.memorizedGlobalAyahs = const [],
    this.audioMode = AudioMode.repeatWird,
    this.cloudSyncEnabled = true,
    this.username = 'حافظ للقرآن',
    this.refCode = 'SANAD',
    this.monthlyPoints = 0,
    this.verifiedReferrals = 0,
    this.lastDailyOpenDate = '',
    this.statsMonth = '',
    this.monthAyahs = 0,
    this.streakDays = 0,
    this.lastWirdDate = '',
    this.totalPoints = 0,
    this.widgetTheme = WidgetTheme.classic,
  });

  WirdPlan copyWith({
    StartMode? mode,
    int? startJuz,
    int? startSurah,
    int? currentSurah,
    int? shortOrderIdx,
    int? chunkIdx,
    int? juzCursor,
    int? totalCompletedAyahs,
    List<int>? memorizedGlobalAyahs,
    AudioMode? audioMode,
    bool? cloudSyncEnabled,
    String? username,
    String? refCode,
    int? monthlyPoints,
    int? verifiedReferrals,
    String? lastDailyOpenDate,
    String? statsMonth,
    int? monthAyahs,
    int? streakDays,
    String? lastWirdDate,
    int? totalPoints,
    WidgetTheme? widgetTheme,
  }) {
    return WirdPlan(
      mode: mode ?? this.mode,
      startJuz: startJuz ?? this.startJuz,
      startSurah: startSurah ?? this.startSurah,
      currentSurah: currentSurah ?? this.currentSurah,
      shortOrderIdx: shortOrderIdx ?? this.shortOrderIdx,
      chunkIdx: chunkIdx ?? this.chunkIdx,
      juzCursor: juzCursor ?? this.juzCursor,
      totalCompletedAyahs: totalCompletedAyahs ?? this.totalCompletedAyahs,
      memorizedGlobalAyahs: memorizedGlobalAyahs ?? this.memorizedGlobalAyahs,
      audioMode: audioMode ?? this.audioMode,
      cloudSyncEnabled: cloudSyncEnabled ?? this.cloudSyncEnabled,
      username: username ?? this.username,
      refCode: refCode ?? this.refCode,
      monthlyPoints: monthlyPoints ?? this.monthlyPoints,
      verifiedReferrals: verifiedReferrals ?? this.verifiedReferrals,
      lastDailyOpenDate: lastDailyOpenDate ?? this.lastDailyOpenDate,
      statsMonth: statsMonth ?? this.statsMonth,
      monthAyahs: monthAyahs ?? this.monthAyahs,
      streakDays: streakDays ?? this.streakDays,
      lastWirdDate: lastWirdDate ?? this.lastWirdDate,
      totalPoints: totalPoints ?? this.totalPoints,
      widgetTheme: widgetTheme ?? this.widgetTheme,
    );
  }

  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _dayBefore(DateTime d) => dayKey(DateTime(d.year, d.month, d.day - 1));

  /// يصفّر عدادات الشهر عند بداية شهر جديد.
  WirdPlan _forMonth(DateTime now) {
    final month = dayKey(now).substring(0, 7);
    if (statsMonth == month) return this;
    // نسخة أقدم بلا statsMonth: نستنتج الشهر من آخر فتح.
    final sameMonth = statsMonth.isEmpty && lastDailyOpenDate.startsWith(month);
    return copyWith(statsMonth: month, monthlyPoints: sameMonth ? monthlyPoints : 0, monthAyahs: sameMonth ? monthAyahs : 0);
  }

  WidgetTheme get unlockedTheme => WidgetTheme.forPoints(totalPoints);

  /// يضيف نقطة، ومع كل ١٠٠ نقطة يتحول الودجت للشكل الجديد تلقائياً.
  WirdPlan _withPoint() {
    final next = copyWith(monthlyPoints: monthlyPoints + 1, totalPoints: totalPoints + 1);
    return next.unlockedTheme == unlockedTheme ? next : next.copyWith(widgetTheme: next.unlockedTheme);
  }

  /// نقطة الفتح اليومي: مرة واحدة كل يوم.
  WirdPlan openedOn(DateTime now) {
    final p = _forMonth(now), today = dayKey(now);
    if (p.lastDailyOpenDate == today) return p;
    return p._withPoint().copyWith(lastDailyOpenDate: today);
  }

  /// إضافة ورد تم تسميعه (بدون تحريك علامة الحفظ).
  WirdPlan withRecited(List<int> ayahs, DateTime now) {
    final p = _forMonth(now), today = dayKey(now);
    final merged = {...p.memorizedGlobalAyahs, ...ayahs}.toList()..sort();
    return p._withPoint().copyWith(
      memorizedGlobalAyahs: merged,
      totalCompletedAyahs: merged.length,
      monthAyahs: p.monthAyahs + merged.length - p.memorizedGlobalAyahs.length,
      streakDays: p.lastWirdDate == today
          ? p.streakDays
          : p.lastWirdDate == _dayBefore(now)
              ? p.streakDays + 1
              : 1,
      lastWirdDate: today,
    );
  }

  /// السلسلة تنقطع لو مر يوم كامل بدون ورد.
  int currentStreak(DateTime now) =>
      lastWirdDate == dayKey(now) || lastWirdDate == _dayBefore(now) ? streakDays : 0;

  Map<String, dynamic> toMap() => {
        'mode': mode.name,
        'startJuz': startJuz,
        'startSurah': startSurah,
        'currentSurah': currentSurah,
        'shortOrderIdx': shortOrderIdx,
        'chunkIdx': chunkIdx,
        'juzCursor': juzCursor,
        'totalCompletedAyahs': totalCompletedAyahs,
        'memorizedGlobalAyahs': memorizedGlobalAyahs,
        'audioMode': audioMode.name,
        'cloudSyncEnabled': cloudSyncEnabled,
        'username': username,
        'refCode': refCode,
        'monthlyPoints': monthlyPoints,
        'verifiedReferrals': verifiedReferrals,
        'lastDailyOpenDate': lastDailyOpenDate,
        'statsMonth': statsMonth,
        'monthAyahs': monthAyahs,
        'streakDays': streakDays,
        'lastWirdDate': lastWirdDate,
        'totalPoints': totalPoints,
        'widgetTheme': widgetTheme.name,
      };

  factory WirdPlan.fromMap(Map<String, dynamic> map) {
    final modeName = map['mode'] as String? ?? 'shortSurahs';
    final mode = StartMode.values.firstWhere(
      (e) => e.name == modeName,
      orElse: () => StartMode.shortSurahs,
    );
    final audioName = map['audioMode'] as String? ?? 'repeatWird';
    final audioMode = AudioMode.values.firstWhere(
      (e) => e.name == audioName,
      orElse: () => AudioMode.repeatWird,
    );
    final rawMem = map['memorizedGlobalAyahs'] as List<dynamic>? ?? const [];
    return WirdPlan(
      mode: mode,
      startJuz: (map['startJuz'] as num?)?.toInt() ?? 30,
      startSurah: (map['startSurah'] as num?)?.toInt() ?? 112,
      currentSurah: (map['currentSurah'] as num?)?.toInt() ?? 112,
      shortOrderIdx: (map['shortOrderIdx'] as num?)?.toInt() ?? 0,
      chunkIdx: (map['chunkIdx'] as num?)?.toInt() ?? 0,
      juzCursor: (map['juzCursor'] as num?)?.toInt() ?? 30,
      totalCompletedAyahs: (map['totalCompletedAyahs'] as num?)?.toInt() ?? 0,
      memorizedGlobalAyahs: rawMem.map((e) => (e as num).toInt()).toList(),
      audioMode: audioMode,
      cloudSyncEnabled: map['cloudSyncEnabled'] as bool? ?? true,
      username: (map['username'] as String?) ?? 'حافظ للقرآن',
      refCode: (map['refCode'] as String?) ?? 'SANAD',
      monthlyPoints: (map['monthlyPoints'] as num?)?.toInt() ?? 0,
      verifiedReferrals: (map['verifiedReferrals'] as num?)?.toInt() ?? 0,
      lastDailyOpenDate: (map['lastDailyOpenDate'] as String?) ?? '',
      statsMonth: (map['statsMonth'] as String?) ?? '',
      monthAyahs: (map['monthAyahs'] as num?)?.toInt() ?? 0,
      streakDays: (map['streakDays'] as num?)?.toInt() ?? 0,
      lastWirdDate: (map['lastWirdDate'] as String?) ?? '',
      // نسخة أقدم بلا إجمالي: نبدأ من نقاط الشهر
      totalPoints: ((map['totalPoints'] ?? map['monthlyPoints']) as num?)?.toInt() ?? 0,
      widgetTheme: WidgetTheme.values.asNameMap()[map['widgetTheme']] ?? WidgetTheme.classic,
    );
  }
}

class AyahToken {
  final String? word;
  final String? ayahNumber;
  const AyahToken.word(this.word) : ayahNumber = null;
  const AyahToken.ayah(this.ayahNumber) : word = null;
}

class DailyWird {
  final String surahTitle;
  final int surahNumber;
  final int pageNumber;
  final int juzNumber;
  final bool showBasmalah; // البسملة تظهر منفصلة فوق الآية الأولى (ما عدا الفاتحة والتوبة)
  final List<int> globalAyahNumbers;
  final List<AyahToken> tokens; // آيات كاملة فقط (بدون قطع نصف آية!)

  const DailyWird({
    required this.surahTitle,
    required this.surahNumber,
    required this.pageNumber,
    required this.juzNumber,
    required this.showBasmalah,
    required this.globalAyahNumbers,
    required this.tokens,
  });

  String get displayText =>
      tokens.map((t) => t.word ?? '(${t.ayahNumber})').join(' ');

  List<String> get allWords => [
        for (final tok in tokens)
          if (tok.word != null) tok.word!,
      ];
}

class WirdRepository {
  static const String basmalahText = 'بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ';

  static const DailyWird fallbackIkhlas = DailyWird(
    surahTitle: 'سورة الإخلاص',
    surahNumber: 112,
    pageNumber: 604,
    juzNumber: 30,
    showBasmalah: true,
    globalAyahNumbers: [6222, 6223, 6224, 6225],
    tokens: [
      AyahToken.word('قُلْ'),
      AyahToken.word('هُوَ'),
      AyahToken.word('اللَّهُ'),
      AyahToken.word('أَحَدٌ'),
      AyahToken.ayah('١'),
      AyahToken.word('اللَّهُ'),
      AyahToken.word('الصَّمَدُ'),
      AyahToken.ayah('٢'),
      AyahToken.word('لَمْ'),
      AyahToken.word('يَلِدْ'),
      AyahToken.word('وَلَمْ'),
      AyahToken.word('يُولَدْ'),
      AyahToken.ayah('٣'),
      AyahToken.word('وَلَمْ'),
      AyahToken.word('يَكُن'),
      AyahToken.word('لَهُ'),
      AyahToken.word('كُفُوًا'),
      AyahToken.word('أَحَدٌ'),
      AyahToken.ayah('٤'),
    ],
  );
}
