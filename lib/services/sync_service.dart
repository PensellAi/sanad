import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/wird_plan.dart';

class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  static const _planKey = 'sanad_wird_plan_v1';
  static const _androidWidgetName = 'SanadWidgetProvider';

  late SharedPreferences _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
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

  Future<void> savePlan(WirdPlan plan, {String userId = 'local_demo_user'}) async {
    await _prefs.setString(_planKey, jsonEncode(plan.toMap()));

    // مزامنة سحابية اختيارية مع Cloud Firestore
    if (plan.cloudSyncEnabled) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .set({
          'plan': plan.toMap(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {
        // لو مفيش إنترنت أو Firebase لسه مش مربوط، التطبيق بيكمل أوفلاين بدون أي أخطاء
      }
    }
  }

  /// إرسال الأربع سطور الحالية إلى الودجت الحقيقي على شاشة الموبايل
  Future<void> pushWirdToHomeWidget(FourLineWird wird) async {
    final lines = wird.plainLines;
    await HomeWidget.saveWidgetData<String>(
      'wird_header',
      '${wird.surahTitle} · ص ${wird.pageNumber}',
    );
    await HomeWidget.saveWidgetData<String>('wird_line_1', lines[0]);
    await HomeWidget.saveWidgetData<String>('wird_line_2', lines[1]);
    await HomeWidget.saveWidgetData<String>('wird_line_3', lines[2]);
    await HomeWidget.saveWidgetData<String>('wird_line_4', lines[3]);
    await HomeWidget.saveWidgetData<String>('sync_status', 'متزامن');
    await HomeWidget.updateWidget(androidName: _androidWidgetName);
  }
}
