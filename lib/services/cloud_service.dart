import 'dart:math' show min;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../firebase_options.dart';
import '../models/cloud_progress.dart';
import '../models/wird_plan.dart';
import 'error_reporter.dart';
import 'leaderboard_service.dart';

/// تسجيل الدخول والمزامنة. كل كتابة هنا مقابلها دالة بنفس المعنى في index.html،
/// و firestore.rules تقبل العمليات دي فقط.
class CloudService {
  CloudService._();
  static final CloudService instance = CloudService._();

  bool available = false;

  /// مهلة تجميع الكتابات المتتالية في كتابة واحدة.
  static const pushDelay = Duration(milliseconds: 1500);

  /// كود دعوة كتبه المستخدم قبل الدخول، يُستخدم مرة واحدة عند إنشاء الحساب.
  String inviteCode = '';

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;
  static const _fromServer = GetOptions(source: Source.server);

  Future<void> init([FirebaseOptions? override]) async {
    final options = override ?? SanadFirebase.options;
    if (options == null) return;
    try {
      await Firebase.initializeApp(options: options);
      available = true;
    } catch (e) {
      reportError('firebase unavailable', e);
    }
  }

  User? get user => available ? _auth.currentUser : null;
  Stream<User?> get userChanges => available ? _auth.authStateChanges() : const Stream.empty();

  bool _googleReady = false;
  Future<OAuthCredential> _googleCredential() async {
    if (!_googleReady) {
      await GoogleSignIn.instance.initialize(serverClientId: SanadFirebase.googleServerClientId);
      _googleReady = true;
    }
    await _forgetGoogleChoice();
    final account = await GoogleSignIn.instance.authenticate();
    return GoogleAuthProvider.credential(idToken: account.authentication.idToken);
  }

  /// أندرويد يتذكر آخر حساب ويدخل به مباشرة. ننساه أولاً حتى يسأل المستخدم في كل مرة.
  Future<void> _forgetGoogleChoice() async {
    try {
      await GoogleSignIn.instance.signOut().timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<void> resetPassword(String email) => _auth.sendPasswordResetEmail(email: email);

  Future<void> signInWithGoogle() async => _auth.signInWithCredential(await _googleCredential());

  Future<void> signInWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  Future<void> signUpWithEmail(String email, String password) =>
      _auth.createUserWithEmailAndPassword(email: email, password: password);

  Future<void> signOut() async {
    await _auth.signOut();
    if (_googleReady) await _forgetGoogleChoice();
  }

  /// هل الحساب بإيميل وكلمة مرور (وليس جوجل)؟
  bool get usesPassword => user?.providerData.any((p) => p.providerId == 'password') ?? false;

  /// حساب صاحب التطبيق (نفس البريد في firestore.rules و index.html): يبعت إشعارات للمسجّلين.
  static const ownerEmail = 'sanadquranapp@gmail.com';
  bool get isOwner => user?.email == ownerEmail && user!.emailVerified;

  /// tools/send_notifications.mjs يرسلها خلال دقائق.
  Future<void> sendBroadcast(String title, String body) => _db
      .collection('broadcasts')
      .add({'title': title, 'body': body, 'sent': false, 'createdAt': FieldValue.serverTimestamp()});

  Future<Map<String, dynamic>?> lastBroadcast() async {
    final q = await _db.collection('broadcasts').orderBy('createdAt', descending: true).limit(1).get(_fromServer);
    return q.docs.isEmpty ? null : q.docs.first.data();
  }

  bool _deleting = false;

  /// يحذف الحساب وبياناته نهائياً. تأكيد الهوية أولاً: لو فشل، لا يُحذف أي شيء.
  Future<void> deleteAccount({String password = ''}) async {
    final user = this.user!;
    if (usesPassword) {
      await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: password));
    } else {
      await user.reauthenticateWithCredential(await _googleCredential());
    }
    _deleting = true;
    try {
      await deleteData(user.uid);
      await user.delete();
    } finally {
      _deleting = false;
    }
    if (_googleReady) {
      try {
        await GoogleSignIn.instance.disconnect();
      } catch (_) {}
    }
  }

  @visibleForTesting
  Future<void> deleteData(String uid) async {
    final codes = await _db.collection('ref_codes').where('uid', isEqualTo: uid).get(_fromServer);
    final batch = _db.batch()..delete(_userDoc(uid));
    for (final doc in [...codes.docs, ...await _ownDocs('push_tokens', 'uid', uid), ...await _ownDocs('name_reports', 'by', uid)]) {
      batch.delete(doc.reference);
    }
    final now = DateTime.now().toUtc();
    for (var m = DateTime.utc(2026); !m.isAfter(now); m = DateTime.utc(m.year, m.month + 1)) {
      final month = m.toIso8601String().substring(0, 7);
      for (final board in ['leaderboards_v2', 'leaderboards']) {
        batch.delete(_db.collection(board).doc(month).collection('users').doc(uid));
      }
    }
    await batch.commit();
  }

  /// إشعارات نسخة الويب لنفس الحساب، والبلاغات التي كتبها.
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _ownDocs(String collection, String field, String uid) async {
    try {
      return (await _db.collection(collection).where(field, isEqualTo: uid).get(_fromServer)).docs;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return const []; // القواعد القديمة على السيرفر: لا يوجد منها شيء بعد
      rethrow;
    }
  }

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) => _db.collection('users').doc(uid);
  DocumentReference<Map<String, dynamic>> _board(String uid) => LeaderboardService.users().doc(uid);

  Future<Map<String, dynamic>?> fetchProfile(String uid) async => (await _userDoc(uid).get(_fromServer)).data();

  Map<String, dynamic> _progress(WirdPlan plan) =>
      {...planToCloud(plan), 'email': user?.email ?? '', 'updatedAt': FieldValue.serverTimestamp()};

  Future<void> pushProfile(String uid, WirdPlan plan) async {
    if (_deleting) return;
    await _userDoc(uid).set(_progress(plan), SetOptions(merge: true));
  }

  /// صاحب كود الدعوة، أو null لو الكود غلط أو كوده هو.
  Future<String?> inviterOf(String code, String uid) async {
    if (!RegExp(r'^SANAD-[A-Z0-9]{4,12}$').hasMatch(code)) return null;
    final inviter = (await _db.collection('ref_codes').doc(code).get(_fromServer)).data()?['uid'] as String?;
    return inviter == uid ? null : inviter;
  }

  /// أول دخول لحساب جديد: الملف ومعه إثبات الدعوة في نفس العملية. بعدها السيرفر لا يقبل دعوة لهذا الحساب،
  /// فلو الكود لم يصل (فتح التطبيق من الأيقونة مثلاً) [ask] تسأله عنه الأول. يعيد true لو الدعوة اتحسبت.
  Future<bool> createProfile(String uid, WirdPlan plan, {String savedCode = '', Future<String?> Function()? ask}) async {
    await user?.reload(); // حساب حُذف من جهاز آخر: يفشل هنا بدل أن نعيد إنشاء ملفه
    var inviter = await inviterOf(inviteCode.isNotEmpty ? inviteCode : savedCode, uid);
    if (inviter == null && ask != null && (user?.emailVerified ?? false)) inviter = await ask(); // السيرفر يقبلها من إيميل مؤكد فقط
    if (user != null && user!.uid != uid) throw StateError('account changed');
    if (inviter != null) {
      try {
        final batch = _db.batch()
          ..set(_userDoc(uid), _progress(plan))
          ..set(_db.collection('referral_claims').doc(uid),
              {'inviterUid': inviter, 'credited': false, 'claimedAt': FieldValue.serverTimestamp()});
        await batch.commit();
        inviteCode = '';
        return true;
      } on FirebaseException catch (e) {
        reportError('referral not accepted', e);
        if (e.code != 'permission-denied') rethrow; // النت وقف: نعيد المحاولة، ولا نضيّع الدعوة
      }
    }
    await _userDoc(uid).set(_progress(plan));
    inviteCode = '';
    return false;
  }

  /// يسجّل كود الدعوة باسم صاحبه، ويعيد الكود المستخدم فعلاً (يتغير لو كان محجوزاً لغيره).
  Future<String> registerRefCode(String uid, String code) async {
    for (var i = 0; i < 3; i++) {
      final ref = _db.collection('ref_codes').doc(code);
      final snap = await ref.get(_fromServer);
      if (snap.exists && snap.data()!['uid'] == uid) return code;
      if (!snap.exists) {
        await ref.set({'uid': uid});
        return code;
      }
      code = WirdPlan.newRefCode();
    }
    return code;
  }

  bool _sameUtcDay(Object? ts, DateTime now) {
    if (ts is! Timestamp) return false;
    final d = ts.toDate().toUtc(), n = now.toUtc();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }

  /// نقطة الفتح اليومي. يعيد نقاط الشهر كما هي على السيرفر.
  Future<int> recordDailyOpen(String uid, String name) async {
    final key = _openKey(uid), points = await _dailyOpen(uid, name);
    _openedOn = key;
    return points;
  }

  String _openedOn = '';
  String _openKey(String uid) => '$uid|${DateTime.now().toUtc().toIso8601String().substring(0, 10)}';

  Future<int> _dailyOpen(String uid, String name) => _db.runTransaction((tx) async {
        final ref = _board(uid), d = (await tx.get(ref)).data();
        if (d == null) {
          tx.set(ref, {
            'username': name, 'monthlyPoints': 1, 'completedWirds': 0, 'verifiedReferrals': 0,
            'wirdsToday': 0, 'lastOpenAt': FieldValue.serverTimestamp(),
          });
          return 1;
        }
        final points = (d['monthlyPoints'] as num).toInt();
        if (_sameUtcDay(d['lastOpenAt'], DateTime.now())) return points;
        tx.update(ref, {'username': name, 'monthlyPoints': points + 1, 'lastOpenAt': FieldValue.serverTimestamp()});
        return points + 1;
      });

  static const wirdsPerDay = 50, quizzesPerDay = 3, quizPoints = 3; // كما في firestore.rules

  /// يحتسب حتى [waiting] ورد مرة واحدة. added = 0: وصل لحد اليوم.
  Future<({int points, int added})> recordWirds(String uid, String name, int waiting) => _addPoints(uid, name, (d) {
        final today = _sameUtcDay(d['lastWirdAt'], DateTime.now()) ? (d['wirdsToday'] as num).toInt() : 0;
        final n = min(min(waiting, 10), wirdsPerDay - today);
        return n <= 0 ? null : (n, {
          'completedWirds': (d['completedWirds'] as num).toInt() + n,
          'wirdsToday': today + n,
          'lastWirdAt': FieldValue.serverTimestamp(),
        });
      });

  /// اختبار مفاجئ عدّاه بدون تلميح.
  Future<({int points, int added})> recordQuiz(String uid, String name) => _addPoints(uid, name, (d) {
        final today = _sameUtcDay(d['lastQuizAt'], DateTime.now()) ? (d['quizzesToday'] as num).toInt() : 0;
        return today >= quizzesPerDay ? null : (quizPoints, {'quizzesToday': today + 1, 'lastQuizAt': FieldValue.serverTimestamp()});
      });

  Future<({int points, int added})> _addPoints(
      String uid, String name, (int, Map<String, dynamic>)? Function(Map<String, dynamic>) change) async {
    // الفتح اليومي مسجّل بالفعل في أغلب الأحوال: لا نقرأه مرة أخرى مع كل ورد
    if (_openedOn != _openKey(uid)) await recordDailyOpen(uid, name);
    return _db.runTransaction((tx) async {
      final ref = _board(uid), d = (await tx.get(ref)).data()!;
      final before = (d['monthlyPoints'] as num).toInt(), more = change(d);
      if (more == null) return (points: before, added: 0);
      tx.update(ref, {'monthlyPoints': before + more.$1, ...more.$2});
      return (points: before + more.$1, added: more.$1);
    });
  }

  /// يصرف دعوات المستخدم: +10 لكل صديق سجّل، مرة واحدة. يعيد نقاط الشهر أو null لو مفيش جديد.
  Future<int?> settleReferrals(String uid) async {
    final claims = await _db.collection('referral_claims')
        .where('inviterUid', isEqualTo: uid).where('credited', isEqualTo: false).limit(10).get(_fromServer);
    int? points;
    for (final claim in claims.docs) {
      points = await _db.runTransaction((tx) async {
        final ref = _board(uid), d = (await tx.get(ref)).data()!;
        final next = (d['monthlyPoints'] as num).toInt() + 10;
        tx.update(claim.reference, {'credited': true});
        tx.update(ref, {
          'monthlyPoints': next,
          'verifiedReferrals': (d['verifiedReferrals'] as num).toInt() + 1,
          'lastClaim': claim.id,
        });
        return next;
      });
    }
    return points;
  }

  Future<void> rename(String uid, String name) => _board(uid).update({'username': name});
}
