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

typedef Leaderboard = ({List<LeaderboardEntry> top, LeaderboardEntry? me, int? myRank});

/// نظام النقاط الشهري وترتيب أول 20 مستخدم في Cloud Firestore
/// القواعد:
/// - فتح التطبيق يومياً: +1 نقطة (مرة واحدة كل يوم)
/// - إتمام تسميع كل ورد: +1 نقطة
/// - اختبار مفاجئ بدون تلميح: +3 نقاط (حتى 3 اختبارات في اليوم)
/// - دعوة صديق يسجّل بحساب موثّق عبر رابطك: +10 نقاط
///
/// هذه الخدمة للقراءة فقط. كتابة النقاط في cloud_service.dart ومحكومة بـ firestore.rules.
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

  static CollectionReference<Map<String, dynamic>> users() =>
      FirebaseFirestore.instance.collection('leaderboards_v2').doc(currentMonthKey()).collection('users');

  static const _fromServer = GetOptions(source: Source.server);

  /// أعلى 20 مستخدم خلال الشهر الحالي، ومعهم ترتيب المستخدم نفسه لو كان خارجهم.
  /// كل فتحة تكلّف ٢٠ قراءة من الباقة: نحتفظ بها ٥ دقائق، إلا لو تغيّر [cacheKey] (نقاط المستخدم أو اسمه).
  Future<Leaderboard> load(String uid, {required String cacheKey}) async {
    final key = '$uid|${currentMonthKey()}|$cacheKey';
    final cached = _cache;
    if (cached != null && cached.key == key && DateTime.now().difference(cached.at) < const Duration(minutes: 5)) return cached.data;
    final data = await _load(uid).timeout(const Duration(seconds: 15));
    _cache = (key: key, at: DateTime.now(), data: data);
    return data;
  }

  ({String key, DateTime at, Leaderboard data})? _cache;

  Future<Leaderboard> _load(String uid) async {
    final top = (await users().orderBy('monthlyPoints', descending: true).limit(20).get(_fromServer))
        .docs.map((d) => LeaderboardEntry.fromMap(d.id, d.data())).toList();
    if (top.any((e) => e.uid == uid)) return (top: top, me: null, myRank: null);
    final mine = await users().doc(uid).get(_fromServer);
    if (!mine.exists) return (top: top, me: null, myRank: null);
    final me = LeaderboardEntry.fromMap(uid, mine.data()!);
    final ahead = await users().where('monthlyPoints', isGreaterThan: me.monthlyPoints).count().get();
    return (top: top, me: me, myRank: (ahead.count ?? 0) + 1);
  }
}
