import 'package:cloud_firestore/cloud_firestore.dart';

class LeaderboardEntry {
  final String uid;
  final String username;
  final int monthlyPoints;
  final int completedWirds;
  final int verifiedReferrals;

  const LeaderboardEntry({
    required this.uid,
    required this.username,
    required this.monthlyPoints,
    required this.completedWirds,
    required this.verifiedReferrals,
  });

  factory LeaderboardEntry.fromMap(String uid, Map<String, dynamic> map) => LeaderboardEntry(
        uid: uid,
        username: (map['username'] as String?) ?? 'حافظ للقرآن',
        monthlyPoints: (map['monthlyPoints'] as num?)?.toInt() ?? 0,
        completedWirds: (map['completedWirds'] as num?)?.toInt() ?? 0,
        verifiedReferrals: (map['verifiedReferrals'] as num?)?.toInt() ?? 0,
      );
}

/// نظام النقاط الشهري وترتيب أول 20 مستخدم في Cloud Firestore
/// القواعد:
/// - فتح التطبيق يومياً: +1 نقطة (مرة واحدة كل يوم)
/// - إتمام تسميع كل ورد: +1 نقطة
/// - دعوة صديق يسجّل بحساب موثّق عبر رابطك: +10 نقاط
///
/// هذه الخدمة للقراءة فقط: كتابة النقاط محكومة بـ firestore.rules وتحتاج مستخدماً مسجلاً
/// عبر Firebase Auth. راجع recordWirdPoint / settleReferrals في index.html.
class LeaderboardService {
  LeaderboardService._();
  static final LeaderboardService instance = LeaderboardService._();

  static const int pointsDailyOpen = 1;
  static const int pointsPerWird = 1;
  static const int pointsPerVerifiedReferral = 10;

  static String currentMonthKey() {
    final now = DateTime.now().toUtc(); // نفس توقيت firestore.rules
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  static String buildInviteLink(String refCode) =>
      'https://pensellai.github.io/sanad/?ref=$refCode';

  /// جلب أعلى 20 مستخدم خلال الشهر الحالي
  Future<List<LeaderboardEntry>> fetchTop20() async {
    try {
      final month = currentMonthKey();
      final snap = await FirebaseFirestore.instance
          .collection('leaderboards_v2')
          .doc(month)
          .collection('users')
          .orderBy('monthlyPoints', descending: true)
          .limit(20)
          .get();
      return snap.docs
          .map((d) => LeaderboardEntry.fromMap(d.id, d.data()))
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
