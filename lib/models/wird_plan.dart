import 'dart:math';
import 'reciter.dart';
import 'widget_theme.dart';

enum StartMode {
  shortSurahs,
  juz,
  surah,
}

enum AudioMode {
  repeatOne,        // كرّر نفس الورد: محفوظ على الجهاز، لأن الودجت يستخدمه (SyncService.repeatOne)
  repeatWird,       // الورد المعروض، ويكمّل على اللي بعده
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
  final Map<String, int> points; // نقاط الحساب لكل شهر كما أكدها السيرفر
  final int guestPoints; // نقاط الجهاز قبل تسجيل الدخول
  final int bonusTier; // أشكال فُتحت بنظام المشاركات القديم
  final int themeTier; // آخر شكل تم تطبيقه تلقائياً
  final Map<String, dynamic> sharedStats;
  final WidgetTheme widgetTheme;
  final int remindHour; // ساعة تذكير الورد، و -1 من غير تذكير
  final String reciter;
  final String quizFreq; // twice | daily | every2 | weekly | off
  final int quizHour; // ساعة الاختبار، و -1 وقت مفاجئ
  final int quizHour2; // الاختبار الثاني في نفس اليوم (twice فقط)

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
    this.username = defaultUsername,
    this.refCode = 'SANAD',
    this.monthlyPoints = 0,
    this.verifiedReferrals = 0,
    this.lastDailyOpenDate = '',
    this.statsMonth = '',
    this.monthAyahs = 0,
    this.streakDays = 0,
    this.lastWirdDate = '',
    this.points = const {},
    this.guestPoints = 0,
    this.bonusTier = 0,
    this.themeTier = 0,
    this.sharedStats = const {},
    this.widgetTheme = WidgetTheme.classic,
    this.remindHour = 19,
    this.quizFreq = 'daily',
    this.quizHour = -1,
    this.quizHour2 = -1,
    this.reciter = Reciter.defaultId,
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
    Map<String, int>? points,
    int? guestPoints,
    int? bonusTier,
    int? themeTier,
    Map<String, dynamic>? sharedStats,
    WidgetTheme? widgetTheme,
    int? remindHour,
    String? quizFreq,
    int? quizHour,
    int? quizHour2,
    String? reciter,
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
      points: points ?? this.points,
      guestPoints: guestPoints ?? this.guestPoints,
      bonusTier: bonusTier ?? this.bonusTier,
      themeTier: themeTier ?? this.themeTier,
      sharedStats: sharedStats ?? this.sharedStats,
      widgetTheme: widgetTheme ?? this.widgetTheme,
      remindHour: remindHour ?? this.remindHour,
      quizFreq: quizFreq ?? this.quizFreq,
      quizHour: quizHour ?? this.quizHour,
      quizHour2: quizHour2 ?? this.quizHour2,
      reciter: reciter ?? this.reciter,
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

  static const defaultUsername = 'حافظ للقرآن';

  /// إحصاءات تعرضها نسخة الويب ويحدّثها التطبيق معها.
  static const sharedStatKeys = ['linesCompleted', 'surahsCompleted', 'weekKey', 'weekWirds', 'review'];

  /// رجع لأول البداية بنفسه: نمشي معاه في المحفوظ لحد أول ورد جديد.
  bool get reviewing => sharedStats['review'] == true;
  WirdPlan withReviewing(bool v) => reviewing == v ? this : copyWith(sharedStats: {...sharedStats, 'review': v});

  static String newRefCode() {
    const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return 'SANAD-${List.generate(8, (_) => abc[r.nextInt(abc.length)]).join()}';
  }

  int get totalPoints => points.values.fold(guestPoints, (a, b) => a + b);

  WidgetTheme get unlockedTheme {
    final byPoints = WidgetTheme.forPoints(totalPoints);
    return bonusTier > byPoints.index ? WidgetTheme.values[bonusTier.clamp(0, WidgetTheme.values.length - 1).toInt()] : byPoints;
  }

  /// مع كل ١٠٠ نقطة يتحول الودجت للشكل الجديد مرة واحدة، وبعدها اختيار المستخدم هو الذي يبقى.
  WirdPlan _withNewTheme() => unlockedTheme.index > themeTier
      ? copyWith(themeTier: unlockedTheme.index, widgetTheme: unlockedTheme)
      : this;

  /// نقطة على الجهاز لمن لم يسجّل دخوله (للأشكال فقط، لا تدخل الترتيب).
  WirdPlan _withGuestPoint([int n = 1]) =>
      copyWith(monthlyPoints: monthlyPoints + n, guestPoints: guestPoints + n)._withNewTheme();

  /// نقاط الشهر كما أكدها السيرفر لحساب مسجّل.
  WirdPlan withServerPoints(String month, int value) =>
      points[month] == value ? this : copyWith(points: {...points, month: value})._withNewTheme();

  /// أول فتح في اليوم. نقاط المسجّلين يحسبها السيرفر.
  WirdPlan openedOn(DateTime now, {bool guest = true}) {
    final p = _forMonth(now), today = dayKey(now);
    if (!guest || p.lastDailyOpenDate == today) return p;
    return p._withGuestPoint().copyWith(lastDailyOpenDate: today);
  }

  /// إضافة ورد تم تسميعه (بدون تحريك علامة الحفظ).
  WirdPlan withRecited(List<int> ayahs, DateTime now, {bool guest = true, bool surahFinished = false, int points = 1}) {
    final p = _forMonth(now), today = dayKey(now);
    final merged = {...p.memorizedGlobalAyahs, ...ayahs}.toList()..sort();
    final added = merged.length - p.memorizedGlobalAyahs.length;
    final week = _weekKey(now), days = p.weekWirds(now);
    days[_weekDay(now)]++;
    int stat(String k) => (p.sharedStats[k] as num?)?.toInt() ?? 0;
    return (guest ? p._withGuestPoint(points) : p).copyWith(
      memorizedGlobalAyahs: merged,
      totalCompletedAyahs: p.totalCompletedAyahs + added,
      monthAyahs: p.monthAyahs + added,
      streakDays: p.lastWirdDate == today
          ? p.streakDays
          : p.lastWirdDate == _dayBefore(now)
              ? p.streakDays + 1
              : 1,
      lastWirdDate: today,
      sharedStats: {
        ...p.sharedStats,
        'linesCompleted': stat('linesCompleted') + 4,
        'surahsCompleted': stat('surahsCompleted') + (surahFinished ? 1 : 0),
        'weekKey': week,
        'weekWirds': days,
      },
    );
  }

  // الأسبوع يبدأ السبت
  static int _weekDay(DateTime now) => (now.weekday + 1) % 7;
  static String _weekKey(DateTime now) => dayKey(DateTime(now.year, now.month, now.day - _weekDay(now)));

  /// أوراد كل يوم في الأسبوع الحالي، من السبت للجمعة.
  List<int> weekWirds(DateTime now) {
    final raw = sharedStats['weekWirds'];
    return sharedStats['weekKey'] == _weekKey(now) && raw is List && raw.length == 7
        ? [for (final v in raw) (v as num).toInt()]
        : List.filled(7, 0);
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
        'points': points,
        'guestPoints': guestPoints,
        'bonusTier': bonusTier,
        'themeTier': themeTier,
        'sharedStats': sharedStats,
        'widgetTheme': widgetTheme.name,
        'remindHour': remindHour,
        'quizFreq': quizFreq,
        'quizHour': quizHour,
        'quizHour2': quizHour2,
        'reciter': reciter,
      };

  /// نفس الاختيارات في index.html (REMIND_HOURS و QUIZ_FREQS و QUIZ_HOURS).
  static const remindHours = {
    6: 'الصبح بدري (٦ الصبح)',
    8: 'الصبح (٨ الصبح)',
    16: 'العصر (٤ العصر)',
    19: 'المغرب (٧ بالليل)',
    22: 'قبل النوم (١٠ بالليل)',
    -1: 'من غير تذكير',
  };
  static const quizFreqs = {
    'twice': 'مرتين في اليوم',
    'daily': 'كل يوم',
    'every2': 'كل يومين',
    'weekly': 'كل أسبوع',
    'off': 'من غير اختبار مفاجئ',
  };
  static const quizHours = {
    -1: 'وقت مفاجئ بالنهار',
    6: '٦ الصبح', 7: '٧ الصبح', 8: '٨ الصبح', 9: '٩ الصبح', 10: '١٠ الصبح', 11: '١١ الصبح',
    12: '١٢ الضهر', 13: '١ الضهر', 14: '٢ الضهر', 15: '٣ العصر', 16: '٤ العصر', 17: '٥ العصر',
    18: '٦ المغرب', 19: '٧ بالليل', 20: '٨ بالليل', 21: '٩ بالليل', 22: '١٠ بالليل', 23: '١١ بالليل',
  };
  static int validQuizHour(Object? v) => quizHours.containsKey(v) ? v as int : -1;
  static int validHour(Object? v) => remindHours.containsKey(v) ? v as int : 19;
  static String validFreq(Object? v) => quizFreqs.containsKey(v) ? v as String : 'daily';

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
    // نسخ أقدم: كل النقاط كانت على الجهاز (totalPoints ثم قبلها monthlyPoints)
    final guestPoints = ((map['guestPoints'] ?? map['totalPoints'] ?? map['monthlyPoints']) as num?)?.toInt() ?? 0;
    final refCode = map['refCode'] as String? ?? '';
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
      username: (map['username'] as String?) ?? defaultUsername,
      refCode: refCode.startsWith('SANAD-') ? refCode : newRefCode(), // كان نفس الكود لكل الناس
      monthlyPoints: (map['monthlyPoints'] as num?)?.toInt() ?? 0,
      verifiedReferrals: (map['verifiedReferrals'] as num?)?.toInt() ?? 0,
      lastDailyOpenDate: (map['lastDailyOpenDate'] as String?) ?? '',
      statsMonth: (map['statsMonth'] as String?) ?? '',
      monthAyahs: (map['monthAyahs'] as num?)?.toInt() ?? 0,
      streakDays: (map['streakDays'] as num?)?.toInt() ?? 0,
      lastWirdDate: (map['lastWirdDate'] as String?) ?? '',
      points: (map['points'] as Map?)?.map((k, v) => MapEntry(k as String, (v as num).toInt())) ?? const {},
      guestPoints: guestPoints,
      bonusTier: (map['bonusTier'] as num?)?.toInt() ?? 0,
      themeTier: (map['themeTier'] as num?)?.toInt() ?? WidgetTheme.forPoints(guestPoints).index,
      sharedStats: Map<String, dynamic>.from(map['sharedStats'] as Map? ?? const {}),
      widgetTheme: WidgetTheme.values.asNameMap()[map['widgetTheme']] ?? WidgetTheme.classic,
      remindHour: validHour(map['remindHour']),
      quizFreq: validFreq(map['quizFreq']),
      quizHour: validQuizHour(map['quizHour']),
      quizHour2: validQuizHour(map['quizHour2']),
      reciter: Reciter.of(map['reciter']).id,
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

  /// هذا الورد ومعه الذي بعده في نفس السورة.
  DailyWird joined(DailyWird next) => DailyWird(
        surahTitle: surahTitle,
        surahNumber: surahNumber,
        pageNumber: pageNumber,
        juzNumber: juzNumber,
        showBasmalah: showBasmalah,
        globalAyahNumbers: [...globalAyahNumbers, ...next.globalAyahNumbers],
        tokens: [...tokens, ...next.tokens],
      );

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
