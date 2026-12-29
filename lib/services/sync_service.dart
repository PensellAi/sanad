import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/reciter.dart';
import '../models/widget_theme.dart';
import '../models/wird_plan.dart';
import 'audio_store.dart';
import 'error_reporter.dart';
import 'quran_api_service.dart';

class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  static const _planKey = 'sanad_wird_plan_v2';
  static const _qualifiedWidgetName = 'com.sanad.app.sanad.SanadWidgetProvider';

  static const _iOSWidgetName = 'SanadWidget'; // kind في ios/SanadWidget/SanadWidget.swift
  static const _appGroupId = 'group.com.sanad.app';

  late SharedPreferences _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    await QuranApiService.deleteOldCache(_prefs);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await HomeWidget.setAppGroupId(_appGroupId);
      } catch (e) {
        reportError('app group unavailable', e);
      }
    }
  }

  static const _ownerKey = 'sanad_owner_uid';

  // تقدم كل حساب في مفتاح مستقل، والزائر في مفتاحه، حتى لا يختلط حسابان على نفس الجهاز.
  String _keyFor(String uid) => uid.isEmpty ? _planKey : '$_planKey:$uid';

  /// صاحب التقدم المعروض ('' = زائر). محفوظ حتى يفتح التطبيق على نفس الحساب بدون إنترنت.
  String get ownerUid => _prefs.getString(_ownerKey) ?? '';
  Future<void> setOwner(String uid) => _prefs.setString(_ownerKey, uid);

  WirdPlan? readPlan(String uid) {
    final raw = _prefs.getString(_keyFor(uid));
    if (raw == null) return null;
    try {
      return WirdPlan.fromMap(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  WirdPlan loadPlan() => readPlan(ownerUid) ?? WirdPlan(refCode: WirdPlan.newRefCode());

  Future<void> savePlan(WirdPlan plan) async {
    await _prefs.setString(_keyFor(ownerUid), jsonEncode(plan.toMap()));
    await AudioStore.instance.useReciter(Reciter.of(plan.reciter));
  }

  /// بعد حذف الحساب: لا يبقى منه شيء على الجهاز.
  Future<void> forget(String uid) async {
    for (final key in [_keyFor(uid), 'sanad_dirty:$uid', 'sanad_provisional:$uid', 'sanad_pending_points:$uid', 'sanad_pending_quizzes:$uid', 'sanad_next_point:$uid']) {
      await _prefs.remove(key);
    }
  }

  /// تكرار نفس الورد بدل الانتقال للتالي (للتطبيق والودجت).
  bool get repeatOne => _prefs.getBool('sanad_repeat_one') ?? false;
  Future<void> setRepeatOne(bool v) async {
    await _prefs.setBool('sanad_repeat_one', v);
    try {
      await HomeWidget.saveWidgetData<bool>('repeat_one', v);
    } catch (_) {}
  }

  /// أسماء أخفاها المستخدم من الترتيب على جهازه هو.
  Set<String> get hiddenUsers => (_prefs.getStringList('sanad_hidden_users') ?? const []).toSet();
  Future<void> setHiddenUsers(Set<String> uids) => _prefs.setStringList('sanad_hidden_users', [...uids]);

  /// كود الدعوة المسجّل فعلاً على السيرفر: لا نعيد التأكد منه مع كل فتح.
  String? get registeredRefCode => _prefs.getString('sanad_ref_registered');
  Future<void> setRegisteredRefCode(String v) => _prefs.setString('sanad_ref_registered', v);

  Future<void> clearGuest() => _prefs.remove(_planKey);

  bool get signInReminderDue =>
      DateTime.now().millisecondsSinceEpoch - (_prefs.getInt('sanad_sign_in_later') ?? 0) >= const Duration(days: 7).inMilliseconds;
  Future<void> snoozeSignInReminder() => _prefs.setInt('sanad_sign_in_later', DateTime.now().millisecondsSinceEpoch);

  /// تغييرات لم يؤكد السيرفر استلامها بعد.
  bool get dirty => _prefs.getBool('sanad_dirty:$ownerUid') ?? false;
  Future<void> setDirty(bool v) => _prefs.setBool('sanad_dirty:$ownerUid', v);

  /// أوراد سُمّعت ولم تُحتسب نقطتها على السيرفر بعد (بدون إنترنت مثلاً). السيرفر يقبل ٥٠ في اليوم، والباقي ينتظر بكرة.
  int pendingPoints(String uid) => _prefs.getInt('sanad_pending_points:$uid') ?? 0;
  Future<void> setPendingPoints(String uid, int n) => _prefs.setInt('sanad_pending_points:$uid', n.clamp(0, 100));

  /// اختبارات مفاجئة عدّاها ولم تُحتسب بعد. منفصلة: رفضها لا يوقف نقاط الأوراد.
  int pendingQuizzes(String uid) => _prefs.getInt('sanad_pending_quizzes:$uid') ?? 0;
  Future<void> setPendingQuizzes(String uid, int n) => _prefs.setInt('sanad_pending_quizzes:$uid', n.clamp(0, 3));

  /// كود دعوة وصل من الموقع مع أول فتح: يظهر جاهزاً في خانة الدعوة.
  String get invite => _prefs.getString('sanad_invite') ?? '';
  Future<void> takeInvite() async {
    try {
      final code = await const MethodChannel('sanad/invite').invokeMethod<String>('take');
      if (code != null) await _prefs.setString('sanad_invite', code);
    } catch (_) {} // منصة بلا القناة
  }

  /// آخر مرة ظهر فيها اختبار على هذا الجهاز.
  DateTime? get quizSeenAt {
    final ms = _prefs.getInt('sanad_quiz_seen');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }
  Future<void> setQuizSeen(DateTime at) => _prefs.setInt('sanad_quiz_seen', at.millisecondsSinceEpoch);

  /// اختبارات أخذ عليها نقاطاً اليوم (يوم السيرفر UTC، فلا نعِد بنقاط يرفضها).
  int scoredQuizzes(DateTime now) {
    final parts = (_prefs.getString('sanad_quiz_day:$ownerUid') ?? '').split('|');
    return parts.length == 2 && parts[0] == WirdPlan.dayKey(now.toUtc()) ? int.tryParse(parts[1]) ?? 0 : 0;
  }
  Future<void> addScoredQuiz(DateTime now) =>
      _prefs.setString('sanad_quiz_day:$ownerUid', '${WirdPlan.dayKey(now.toUtc())}|${scoredQuizzes(now) + 1}');

  /// السيرفر يقبل نقطة كل ٣٠ ثانية.
  DateTime nextPointAt(String uid) => DateTime.fromMillisecondsSinceEpoch(_prefs.getInt('sanad_next_point:$uid') ?? 0);
  Future<void> setNextPointAt(String uid, DateTime t) => _prefs.setInt('sanad_next_point:$uid', t.millisecondsSinceEpoch);

  /// تقدم زائر معروض داخل حساب لم نتأكد بعد من وجود نسخة سحابية له.
  bool get provisional => _prefs.getBool('sanad_provisional:$ownerUid') ?? false;
  Future<void> setProvisional(bool v) => _prefs.setBool('sanad_provisional:$ownerUid', v);

  /// فشل تحديث الودجت لا يجب أن يؤثر على عرض الورد داخل التطبيق.
  Future<void> pushWirdToHomeWidget(DailyWird wird, WidgetTheme theme) async {
    try {
      await _writeHomeWidget(wird, theme);
    } catch (e) {
      reportError('home widget update failed', e);
    }
  }

  /// الأوراد التي يتنقل بينها الودجت بنفسه بدون فتح التطبيق.
  Future<void> pushWirdListToHomeWidget(List<DailyWird> wirds, int today) async {
    try {
      await HomeWidget.saveWidgetData<String>('wird_list', jsonEncode([
        for (final w in wirds)
          {'header': _header(w), 'basmalah': _basmalah(w), 'text': _forSystemFont(w.displayText), 'urls': _urls(w)},
      ]));
      await HomeWidget.saveWidgetData<int>('wird_today_idx', today);
      await HomeWidget.updateWidget(qualifiedAndroidName: _qualifiedWidgetName, iOSName: _iOSWidgetName);
    } catch (e) {
      reportError('home widget list failed', e);
    }
  }

  static String _header(DailyWird w) => 'سند · ${w.surahTitle}';
  static String _basmalah(DailyWird w) => w.showBasmalah ? WirdRepository.basmalahText : '';
  static String _urls(DailyWird w) => w.globalAyahNumbers.map(AudioStore.instance.reciter.url).join(',');

  /// الودجت يستخدم خط النظام، وقد لا يدعم رموز التنوين المتتابع: نكتبها تنويناً عادياً.
  static String _forSystemFont(String s) => s
      .replaceAll('\u08F0', '\u064B')
      .replaceAll('\u08F1', '\u064C')
      .replaceAll('\u08F2', '\u064D');

  Future<void> _writeHomeWidget(DailyWird wird, WidgetTheme theme) async {
    await HomeWidget.saveWidgetData<String>('widget_theme', theme.name);
    await HomeWidget.saveWidgetData<String>('wird_header', _header(wird));
    await HomeWidget.saveWidgetData<String>('wird_basmalah', _basmalah(wird));
    await HomeWidget.saveWidgetData<String>('wird_text', _forSystemFont(wird.displayText));
    await HomeWidget.saveWidgetData<String>('wird_audio_urls', _urls(wird));
    await HomeWidget.saveWidgetData<String>('sync_status', ownerUid.isEmpty ? 'محلي' : 'متزامن');
    await HomeWidget.updateWidget(qualifiedAndroidName: _qualifiedWidgetName, iOSName: _iOSWidgetName);
  }
}
