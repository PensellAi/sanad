import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'error_reporter.dart';

/// تحديث نسخة الأندرويد المثبتة من الموقع (المقابل: AppUpdate.kt).
class UpdateService {
  UpdateService._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress') progress.value = call.arguments as int;
    });
  }
  static final instance = UpdateService._();
  static const _channel = MethodChannel('sanad/update');
  static final _apk = Uri.parse('https://github.com/PensellAi/sanad/releases/latest/download/sanad.apk');

  final available = ValueNotifier<bool>(false);
  final progress = ValueNotifier<int?>(null); // نسبة التنزيل، أو null لو لا يوجد تنزيل
  DateTime? _checkedAt;

  Future<void> check() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android || progress.value != null) return;
    final now = DateTime.now();
    if (_checkedAt != null && now.difference(_checkedAt!) < const Duration(minutes: 5)) return;
    _checkedAt = now;
    try {
      available.value = await _channel.invokeMethod<int>('check') != null;
    } catch (e) {
      reportError('update check failed', e);
    }
  }

  /// ينزّل النسخة الجديدة ويفتح شاشة التثبيت. لو تعذّر، ينزّلها المتصفح.
  Future<void> install() async {
    if (progress.value != null) return;
    progress.value = 0;
    try {
      await _channel.invokeMethod<void>('install');
    } catch (e) {
      reportError('update failed', e);
      await launchUrl(_apk, mode: LaunchMode.externalApplication);
    } finally {
      progress.value = null;
    }
  }
}
