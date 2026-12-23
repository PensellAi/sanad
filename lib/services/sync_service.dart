import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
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

  WirdPlan loadPlan() {
    final raw = _prefs.getString(_planKey);
    if (raw == null) return const WirdPlan();
    try {
      return WirdPlan.fromMap(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const WirdPlan();
    }
  }

  /// uid المستخدم من Firebase Auth. يبقى null حتى يُضاف تسجيل دخول حقيقي،
  /// وبدونه لا يُرسل شيء للسحابة (كان الجميع يكتب فوق مستند واحد مشترك).
  String? cloudUid;

  Future<void> savePlan(WirdPlan plan) async {
    await _prefs.setString(_planKey, jsonEncode(plan.toMap()));

    final userId = cloudUid;
    if (plan.cloudSyncEnabled && userId != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .set({
          'plan': plan.toMap(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
    }
  }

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
    await HomeWidget.saveWidgetData<String>('sync_status', cloudUid == null ? 'محلي' : 'متزامن');
    await HomeWidget.updateWidget(qualifiedAndroidName: _qualifiedWidgetName, iOSName: _iOSWidgetName);
  }
}
