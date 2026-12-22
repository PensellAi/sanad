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
    );
  }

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
