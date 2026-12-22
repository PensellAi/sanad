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
/// - دعوة صديق ويدخل التطبيق فعلياً عبر رابطك: +10 نقاط
class LeaderboardService {
  LeaderboardService._();
  static final LeaderboardService instance = LeaderboardService._();

  static const int pointsDailyOpen = 1;
  static const int pointsPerWird = 1;
  static const int pointsPerVerifiedReferral = 10;

  static String currentMonthKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  static String buildInviteLink(String refCode) =>
      'https://pensellai.github.io/sanad/?ref=$refCode';

  Future<void> syncUserScore({
    required String uid,
    required String username,
    required int monthlyPoints,
    required int completedWirds,
    required int verifiedReferrals,
    required String refCode,
  }) async {
    try {
      final month = currentMonthKey();
      await FirebaseFirestore.instance
          .collection('leaderboards')
          .doc(month)
          .collection('users')
          .doc(uid)
          .set({
        'username': username,
        'monthlyPoints': monthlyPoints,
        'completedWirds': completedWirds,
        'verifiedReferrals': verifiedReferrals,
        'refCode': refCode,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// جلب أعلى 20 مستخدم خلال الشهر الحالي
  Future<List<LeaderboardEntry>> fetchTop20() async {
    try {
      final month = currentMonthKey();
      final snap = await FirebaseFirestore.instance
          .collection('leaderboards')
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

  /// تُستدعى عند فتح مستخدم جديد عبر رابط دعوة (?ref=CODE)
  /// تمنح صاحب الكود +10 نقاط بشرط عدم التكرار لنفس المستخدم الجديد.
  Future<void> creditVerifiedReferral({
    required String inviterRefCode,
    required String newUserUid,
  }) async {
    try {
      final db = FirebaseFirestore.instance;
      final claimRef = db.collection('referral_claims').doc(newUserUid);
      final existing = await claimRef.get();
      if (existing.exists) return;

      final month = currentMonthKey();
      final q = await db
          .collection('leaderboards')
          .doc(month)
          .collection('users')
          .where('refCode', isEqualTo: inviterRefCode)
          .limit(1)
          .get();
      if (q.docs.isEmpty) return;

      await claimRef.set({
        'inviterRefCode': inviterRefCode,
        'claimedAt': FieldValue.serverTimestamp(),
      });
      await q.docs.first.reference.update({
        'monthlyPoints': FieldValue.increment(pointsPerVerifiedReferral),
        'verifiedReferrals': FieldValue.increment(1),
      });
    } catch (_) {}
  }
}
