import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/widget_theme.dart';
import '../models/wird_plan.dart';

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
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await HomeWidget.setAppGroupId(_appGroupId);
      } catch (e) {
        debugPrint('sanad: app group unavailable: $e');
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

  Future<void> savePlan(WirdPlan plan) => _prefs.setString(_keyFor(ownerUid), jsonEncode(plan.toMap()));

  /// بعد حذف الحساب: لا يبقى منه شيء على الجهاز.
  Future<void> forget(String uid) async {
    for (final key in [_keyFor(uid), 'sanad_dirty:$uid', 'sanad_provisional:$uid']) {
      await _prefs.remove(key);
    }
  }

  Future<void> clearGuest() => _prefs.remove(_planKey);

  /// تغييرات لم يؤكد السيرفر استلامها بعد.
  bool get dirty => _prefs.getBool('sanad_dirty:$ownerUid') ?? false;
  Future<void> setDirty(bool v) => _prefs.setBool('sanad_dirty:$ownerUid', v);

  /// تقدم زائر معروض داخل حساب لم نتأكد بعد من وجود نسخة سحابية له.
  bool get provisional => _prefs.getBool('sanad_provisional:$ownerUid') ?? false;
  Future<void> setProvisional(bool v) => _prefs.setBool('sanad_provisional:$ownerUid', v);

  /// فشل تحديث الودجت لا يجب أن يؤثر على عرض الورد داخل التطبيق.
  Future<void> pushWirdToHomeWidget(DailyWird wird, WidgetTheme theme) async {
    try {
      await _writeHomeWidget(wird, theme);
    } catch (e) {
      debugPrint('sanad: home widget update failed: $e');
    }
  }

  /// الودجت يستخدم خط النظام، وقد لا يدعم رموز التنوين المتتابع: نكتبها تنويناً عادياً.
  static String _forSystemFont(String s) => s
      .replaceAll('\u08F0', '\u064B')
      .replaceAll('\u08F1', '\u064C')
      .replaceAll('\u08F2', '\u064D');

  Future<void> _writeHomeWidget(DailyWird wird, WidgetTheme theme) async {
    await HomeWidget.saveWidgetData<String>('widget_theme', theme.name);
    await HomeWidget.saveWidgetData<String>(
      'wird_header',
      'سند · ${wird.surahTitle}',
    );
    await HomeWidget.saveWidgetData<String>(
      'wird_basmalah',
      wird.showBasmalah ? WirdRepository.basmalahText : '',
    );
    await HomeWidget.saveWidgetData<String>('wird_text', _forSystemFont(wird.displayText));
    final urls = wird.globalAyahNumbers
        .map((id) => 'https://cdn.islamic.network/quran/audio/128/ar.alafasy/$id.mp3')
        .join(',');
    await HomeWidget.saveWidgetData<String>('wird_audio_urls', urls);
    await HomeWidget.saveWidgetData<String>('sync_status', ownerUid.isEmpty ? 'محلي' : 'متزامن');
    await HomeWidget.updateWidget(qualifiedAndroidName: _qualifiedWidgetName, iOSName: _iOSWidgetName);
  }
}
