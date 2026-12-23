import 'widget_theme.dart';
import 'wird_plan.dart';

/// مستند users/{uid} مشترك مع نسخة الويب (progressDoc في index.html): نفس الحقول ونفس المعاني.

/// "1-7,6222-6225" بدل آلاف الأرقام في كل حفظ.
String encodeAyahRanges(List<int> ayahs) {
  final s = ayahs.toSet().toList()..sort();
  final out = <String>[];
  for (var i = 0; i < s.length;) {
    var j = i;
    while (j + 1 < s.length && s[j + 1] == s[j] + 1) {
      j++;
    }
    out.add(i == j ? '${s[i]}' : '${s[i]}-${s[j]}');
    i = j + 1;
  }
  return out.join(',');
}

List<int> decodeAyahRanges(String text) => [
      for (final m in RegExp(r'(\d+)(?:-(\d+))?').allMatches(text))
        for (var i = int.parse(m[1]!); i <= int.parse(m[2] ?? m[1]!) && i <= 6236; i++) i,
    ];

int _int(Object? v, [int or = 0]) => v is num ? v.toInt() : or;
Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : {};

Map<String, dynamic> planToCloud(WirdPlan p) => {
      'settings': {
        'mode': p.mode.name,
        'startJuz': p.startJuz,
        'startSurah': p.startSurah,
        'widgetTheme': p.widgetTheme.name,
      },
      'stats': {
        ...p.sharedStats,
        'ayahsMemorized': p.totalCompletedAyahs,
        'memorized': encodeAyahRanges(p.memorizedGlobalAyahs),
        'monthKey': p.statsMonth,
        'monthAyahs': p.monthAyahs,
        'streakDays': p.streakDays,
        'lastWirdDate': p.lastWirdDate,
        'refCode': p.refCode,
        'username': p.username == WirdPlan.defaultUsername ? '' : p.username,
        'points': p.points,
        'guestPoints': p.guestPoints,
        'bonusTier': p.bonusTier,
        'themeTier': p.themeTier,
      },
      'currentSurah': p.currentSurah,
      'shortOrderIdx': p.shortOrderIdx,
      'chunkIdx': p.chunkIdx,
      'juzCursor': p.juzCursor,
    };

/// [local] يعطي ما لا يُحفظ في السحابة (وضع الصوت مثلاً).
WirdPlan planFromCloud(Map<String, dynamic> doc, WirdPlan local) {
  final settings = _map(doc['settings']), stats = _map(doc['stats']);
  // حسابات قديمة فتحت ثيمات بنظام المشاركات (نفس منطق applyProgress في الويب)
  final shares = _int(stats['sharesCount']);
  final oldTier = shares >= 3 ? 2 : (shares >= 1 ? 1 : 0);
  final name = stats['username'] as String? ?? '';
  return local.copyWith(
    mode: StartMode.values.asNameMap()[settings['mode']] ?? StartMode.shortSurahs,
    startJuz: _int(settings['startJuz'], 30),
    startSurah: _int(settings['startSurah'], 112),
    widgetTheme: WidgetTheme.values.asNameMap()[settings['widgetTheme']] ?? WidgetTheme.classic,
    currentSurah: _int(doc['currentSurah'], 112),
    shortOrderIdx: _int(doc['shortOrderIdx']),
    chunkIdx: _int(doc['chunkIdx']),
    juzCursor: _int(doc['juzCursor'], 30),
    totalCompletedAyahs: _int(stats['ayahsMemorized']),
    memorizedGlobalAyahs: decodeAyahRanges(stats['memorized'] as String? ?? ''),
    statsMonth: stats['monthKey'] as String? ?? '',
    monthAyahs: _int(stats['monthAyahs']),
    streakDays: _int(stats['streakDays']),
    lastWirdDate: stats['lastWirdDate'] as String? ?? '',
    refCode: stats['refCode'] as String? ?? local.refCode,
    username: name.isEmpty ? WirdPlan.defaultUsername : name,
    points: _map(stats['points']).map((k, v) => MapEntry(k, _int(v))),
    guestPoints: _int(stats['guestPoints']),
    bonusTier: _int(stats['bonusTier'], oldTier),
    themeTier: _int(stats['themeTier'], oldTier),
    sharedStats: {
      for (final k in WirdPlan.sharedStatKeys)
        if (stats[k] != null) k: stats[k],
    },
  );
}

/// المستخدم اختار تقدم الجهاز بدل تقدم الحساب: النقاط والاسم وكود الدعوة تبقى من الحساب.
WirdPlan keepDeviceProgress(WirdPlan device, WirdPlan cloud) => device.copyWith(
      points: cloud.points,
      guestPoints: device.guestPoints + cloud.guestPoints,
      username: cloud.username,
      refCode: cloud.refCode,
      bonusTier: cloud.bonusTier > device.bonusTier ? cloud.bonusTier : device.bonusTier,
      themeTier: cloud.themeTier > device.themeTier ? cloud.themeTier : device.themeTier,
    );
