import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/wird_plan.dart';

class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  static const _planKey = 'sanad_wird_plan_v2';
  static const _qualifiedWidgetName = 'com.sanad.app.sanad.SanadWidgetProvider';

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

    if (plan.cloudSyncEnabled) {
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

  Future<void> pushWirdToHomeWidget(DailyWird wird) async {
    await HomeWidget.saveWidgetData<String>(
      'wird_header',
      'سند · ${wird.surahTitle}',
    );
    await HomeWidget.saveWidgetData<String>(
      'wird_basmalah',
      wird.showBasmalah ? WirdRepository.basmalahText : '',
    );
    await HomeWidget.saveWidgetData<String>('wird_text', wird.displayText);
    final urls = wird.globalAyahNumbers
        .map((id) => 'https://cdn.islamic.network/quran/audio/128/ar.alafasy/$id.mp3')
        .join(',');
    await HomeWidget.saveWidgetData<String>('wird_audio_urls', urls);
    await HomeWidget.saveWidgetData<String>('sync_status', 'متزامن');
    await HomeWidget.updateWidget(qualifiedAndroidName: _qualifiedWidgetName);
  }
}
