enum StartMode {
  shortSurahs, // السور الصغيرة (جزء عمّ)
  juz,         // البدء من جزء معين
  surah,       // البدء من سورة معينة
}

class WirdPlan {
  final StartMode mode;
  final int startJuz;       // 1..30
  final int startSurah;     // 1..114
  final int stepIndex;      // التقدم المتسلسل (كل خطوة = ٤ سطور)
  final int totalCompletedLines;
  final bool cloudSyncEnabled;

  const WirdPlan({
    this.mode = StartMode.shortSurahs,
    this.startJuz = 30,
    this.startSurah = 112,
    this.stepIndex = 0,
    this.totalCompletedLines = 0,
    this.cloudSyncEnabled = true,
  });

  WirdPlan copyWith({
    StartMode? mode,
    int? startJuz,
    int? startSurah,
    int? stepIndex,
    int? totalCompletedLines,
    bool? cloudSyncEnabled,
  }) {
    return WirdPlan(
      mode: mode ?? this.mode,
      startJuz: startJuz ?? this.startJuz,
      startSurah: startSurah ?? this.startSurah,
      stepIndex: stepIndex ?? this.stepIndex,
      totalCompletedLines: totalCompletedLines ?? this.totalCompletedLines,
      cloudSyncEnabled: cloudSyncEnabled ?? this.cloudSyncEnabled,
    );
  }

  Map<String, dynamic> toMap() => {
        'mode': mode.name,
        'startJuz': startJuz,
        'startSurah': startSurah,
        'stepIndex': stepIndex,
        'totalCompletedLines': totalCompletedLines,
        'cloudSyncEnabled': cloudSyncEnabled,
      };

  factory WirdPlan.fromMap(Map<String, dynamic> map) {
    final modeName = map['mode'] as String? ?? 'shortSurahs';
    final mode = StartMode.values.firstWhere(
      (e) => e.name == modeName,
      orElse: () => StartMode.shortSurahs,
    );
    return WirdPlan(
      mode: mode,
      startJuz: (map['startJuz'] as num?)?.toInt() ?? 30,
      startSurah: (map['startSurah'] as num?)?.toInt() ?? 112,
      stepIndex: (map['stepIndex'] as num?)?.toInt() ?? 0,
      totalCompletedLines: (map['totalCompletedLines'] as num?)?.toInt() ?? 0,
      cloudSyncEnabled: map['cloudSyncEnabled'] as bool? ?? true,
    );
  }
}

class AyahToken {
  final String? word;
  final String? ayahNumber;
  const AyahToken.word(this.word) : ayahNumber = null;
  const AyahToken.ayah(this.ayahNumber) : word = null;
}

class FourLineWird {
  final String surahTitle;
  final int surahNumber;
  final int pageNumber;
  final int juzNumber;
  final int globalAyahStart;
  final int globalAyahCount;
  final List<List<AyahToken>> lines; // ٤ سطور بالظبط

  const FourLineWird({
    required this.surahTitle,
    required this.surahNumber,
    required this.pageNumber,
    required this.juzNumber,
    required this.globalAyahStart,
    required this.globalAyahCount,
    required this.lines,
  });

  List<String> get plainLines => lines
      .map((line) => line
          .map((t) => t.word ?? '(${t.ayahNumber})')
          .join(' '))
      .toList();

  List<String> get allWords => [
        for (final line in lines)
          for (final tok in line)
            if (tok.word != null) tok.word!,
      ];
}

/// بيانات مبدئية متسلسلة للتجربة المباشرة — في الإنتاج يتم ربطها بقاعدة بيانات مصحف حفص عن عاصم كاملة (604 صفحة)
/// مقسّمة بالضبط إلى شرائح من ٤ سطور متتالية.
class WirdRepository {
  static const Map<int, String> surahNames = {
    1: 'الفاتحة',
    2: 'البقرة',
    18: 'الكهف',
    36: 'يس',
    55: 'الرحمن',
    67: 'الملك',
    78: 'النبأ',
    112: 'الإخلاص',
    113: 'الفلق',
    114: 'الناس',
  };

  static final List<FourLineWird> _sampleSequence = [
    const FourLineWird(
      surahTitle: 'سورة الإخلاص',
      surahNumber: 112,
      pageNumber: 604,
      juzNumber: 30,
      globalAyahStart: 6222,
      globalAyahCount: 4,
      lines: [
        [AyahToken.word('قُلْ'), AyahToken.word('هُوَ'), AyahToken.word('اللَّهُ'), AyahToken.word('أَحَدٌ'), AyahToken.ayah('١')],
        [AyahToken.word('اللَّهُ'), AyahToken.word('الصَّمَدُ'), AyahToken.ayah('٢')],
        [AyahToken.word('لَمْ'), AyahToken.word('يَلِدْ'), AyahToken.word('وَلَمْ'), AyahToken.word('يُولَدْ'), AyahToken.ayah('٣')],
        [AyahToken.word('وَلَمْ'), AyahToken.word('يَكُن'), AyahToken.word('لَهُ'), AyahToken.word('كُفُوًا'), AyahToken.word('أَحَدٌ'), AyahToken.ayah('٤')],
      ],
    ),
    const FourLineWird(
      surahTitle: 'سورة الفاتحة',
      surahNumber: 1,
      pageNumber: 1,
      juzNumber: 1,
      globalAyahStart: 1,
      globalAyahCount: 7,
      lines: [
        [AyahToken.word('بِسْمِ'), AyahToken.word('اللَّهِ'), AyahToken.word('الرَّحْمَنِ'), AyahToken.word('الرَّحِيمِ'), AyahToken.ayah('١'), AyahToken.word('الْحَمْدُ'), AyahToken.word('لِلَّهِ'), AyahToken.word('رَبِّ'), AyahToken.word('الْعَالَمِينَ'), AyahToken.ayah('٢')],
        [AyahToken.word('الرَّحْمَنِ'), AyahToken.word('الرَّحِيمِ'), AyahToken.ayah('٣'), AyahToken.word('مَالِكِ'), AyahToken.word('يَوْمِ'), AyahToken.word('الدِّينِ'), AyahToken.ayah('٤')],
        [AyahToken.word('إِيَّاكَ'), AyahToken.word('نَعْبُدُ'), AyahToken.word('وَإِيَّاكَ'), AyahToken.word('نَسْتَعِينُ'), AyahToken.ayah('٥'), AyahToken.word('اهْدِنَا'), AyahToken.word('الصِّرَاطَ'), AyahToken.word('الْمُسْتَقِيمَ'), AyahToken.ayah('٦')],
        [AyahToken.word('صِرَاطَ'), AyahToken.word('الَّذِينَ'), AyahToken.word('أَنْعَمْتَ'), AyahToken.word('عَلَيْهِمْ'), AyahToken.word('غَيْرِ'), AyahToken.word('الْمَغْضُوبِ'), AyahToken.word('عَلَيْهِمْ'), AyahToken.word('وَلَا'), AyahToken.word('الضَّالِّينَ'), AyahToken.ayah('٧')],
      ],
    ),
    const FourLineWird(
      surahTitle: 'سورة الملك',
      surahNumber: 67,
      pageNumber: 562,
      juzNumber: 29,
      globalAyahStart: 5242,
      globalAyahCount: 3,
      lines: [
        [AyahToken.word('تَبَارَكَ'), AyahToken.word('الَّذِي'), AyahToken.word('بِيَدِهِ'), AyahToken.word('الْمُلْكُ'), AyahToken.word('وَهُوَ'), AyahToken.word('عَلَى'), AyahToken.word('كُلِّ'), AyahToken.word('شَيْءٍ'), AyahToken.word('قَدِيرٌ'), AyahToken.ayah('١')],
        [AyahToken.word('الَّذِي'), AyahToken.word('خَلَقَ'), AyahToken.word('الْمَوْتَ'), AyahToken.word('وَالْحَيَاةَ'), AyahToken.word('لِيَبْلُوَكُمْ'), AyahToken.word('أَيُّكُمْ'), AyahToken.word('أَحْسَنُ')],
        [AyahToken.word('عَمَلًا'), AyahToken.word('وَهُوَ'), AyahToken.word('الْعَزِيزُ'), AyahToken.word('الْغَفُورُ'), AyahToken.ayah('٢'), AyahToken.word('الَّذِي'), AyahToken.word('خَلَقَ'), AyahToken.word('سَبْعَ'), AyahToken.word('سَمَاوَاتٍ')],
        [AyahToken.word('طِبَاقًا'), AyahToken.word('مَا'), AyahToken.word('تَرَى'), AyahToken.word('فِي'), AyahToken.word('خَلْقِ'), AyahToken.word('الرَّحْمَنِ'), AyahToken.word('مِن'), AyahToken.word('تَفَاوُتٍ'), AyahToken.word('فَارْجِعِ'), AyahToken.word('الْبَصَرَ'), AyahToken.word('هَلْ'), AyahToken.word('تَرَى'), AyahToken.word('مِن'), AyahToken.word('فُطُورٍ'), AyahToken.ayah('٣')],
      ],
    ),
  ];

  static FourLineWird get fallbackIkhlas => _sampleSequence.first;

  static FourLineWird getWirdForPlan(WirdPlan plan) {
    // في النسخة الكاملة يتم جلب الأربع سطور التالية مباشرة من ملف JSON المحلي للمصحف حسب (startJuz / startSurah + stepIndex)
    int startIdx = 0;
    if (plan.mode == StartMode.juz) {
      startIdx = plan.startJuz == 29 ? 2 : (plan.startJuz == 1 ? 1 : 0);
    } else if (plan.mode == StartMode.surah) {
      startIdx = plan.startSurah == 67 ? 2 : (plan.startSurah == 1 ? 1 : 0);
    }
    final idx = (startIdx + plan.stepIndex) % _sampleSequence.length;
    return _sampleSequence[idx];
  }
}
