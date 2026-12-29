import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'cloud_service.dart';
import 'error_reporter.dart';

typedef AppUser = ({String uid, String name, String email, int ayahs, DateTime? lastSeen});

/// اسم عليه بلاغ أو أكتر. [ids] مستندات البلاغات نفسها.
typedef NameReport = ({String uid, String name, List<String> ids});

/// بلاغات الأسماء، وما يراه صاحب التطبيق وحده (firestore.rules ترفض غيره). المقابل: «بلاغات الأسماء» في index.html.
class ModerationService {
  static ModerationService instance = ModerationService();
  static const pageSize = 500; // كل مستخدم يظهر في القائمة يكلّف قراءة واحدة من الباقة

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  static const _fromServer = GetOptions(source: Source.server);
  DocumentReference<Map<String, dynamic>> get _names => _db.collection('moderation').doc('names');

  /// أسماء أخفاها صاحب التطبيق عن الكل: الحساب والاسم. لو صاحبه كتب اسماً غيره، يظهر الجديد.
  Future<Map<String, String>> hiddenNames() async {
    try {
      return _hidden((await _names.get(_fromServer)).data());
    } catch (e) {
      reportError('hidden names', e); // القواعد القديمة، أو النت قطع: الترتيب نفسه أهم
      return const {};
    }
  }

  @visibleForTesting
  static Map<String, String> parseHidden(Map<String, dynamic>? doc) => _hidden(doc);
  static Map<String, String> _hidden(Map<String, dynamic>? doc) => {
        for (final e in ((doc?['names'] as Map?) ?? const {}).entries)
          if (e.value is String) e.key as String: e.value as String,
      };

  /// بلاغ واحد من كل مستخدم عن كل حساب. لا يراه إلا صاحب التطبيق.
  Future<void> report(String uid, String name) {
    final me = CloudService.instance.user!.uid;
    return _db.collection('name_reports').doc('${uid}_$me')
        .set({'uid': uid, 'name': name, 'by': me, 'at': FieldValue.serverTimestamp()})
        .timeout(const Duration(seconds: 15));
  }

  // ===== صاحب التطبيق =====
  Future<int> countUsers() async => (await _db.collection('users').count().get()).count ?? 0;

  /// [after]: آخر حساب في الدفعة السابقة، أو '' للأولى.
  Future<List<AppUser>> users(String after) async {
    var q = _db.collection('users').orderBy(FieldPath.documentId).limit(pageSize);
    if (after.isNotEmpty) q = q.startAfter([after]);
    return [for (final d in (await q.get(_fromServer)).docs) userOf(d.id, d.data())];
  }

  @visibleForTesting
  static AppUser userOf(String uid, Map<String, dynamic> d) {
    final stats = d['stats'] is Map ? d['stats'] as Map : const {}, at = d['updatedAt'];
    return (
      uid: uid,
      name: stats['username'] as String? ?? '',
      email: d['email'] as String? ?? '',
      ayahs: (stats['ayahsMemorized'] as num?)?.toInt() ?? 0,
      lastSeen: at is Timestamp ? at.toDate() : null,
    );
  }

  Future<List<NameReport>> reports() async => group([
        for (final d in (await _db.collection('name_reports').limit(200).get(_fromServer)).docs)
          (id: d.id, uid: d['uid'] as String, name: d['name'] as String),
      ]);

  /// بلاغات نفس الاسم مع بعض، والأكتر أولاً.
  @visibleForTesting
  static List<NameReport> group(List<({String id, String uid, String name})> docs) {
    final out = <(String, String), List<String>>{};
    for (final d in docs) {
      (out[(d.uid, d.name)] ??= []).add(d.id);
    }
    return [for (final e in out.entries) (uid: e.key.$1, name: e.key.$2, ids: e.value)]
      ..sort((a, b) => b.ids.length - a.ids.length);
  }

  /// [hide]: الاسم يختفي عند الكل. وإلا نتجاهل البلاغ. في الحالتين البلاغات تتمسح.
  Future<void> resolve(NameReport r, {required bool hide}) {
    final batch = _db.batch();
    if (hide) batch.set(_names, {'names': {r.uid: r.name}}, SetOptions(merge: true));
    for (final id in r.ids) {
      batch.delete(_db.collection('name_reports').doc(id));
    }
    return batch.commit();
  }

  Future<void> restore(String uid) =>
      _names.set({'names': {uid: FieldValue.delete()}}, SetOptions(merge: true));
}
