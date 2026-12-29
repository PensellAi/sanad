import 'package:flutter/services.dart';

/// إذن المايك بدون أن يبحث المستخدم في إعدادات الموبايل (المقابل: MicPermission.kt).
class MicPermission {
  static const _channel = MethodChannel('sanad/mic');

  static Future<bool> allowed() => _call('allowed');

  /// يعرض سؤال أندرويد، أو يفتح صفحة سند في الإعدادات لو أندرويد لم يعد يعرضه.
  static Future<bool> ask() => _call('ask');

  /// الشاشة لا تنطفئ أثناء التسميع: من غير لمس الموبايل كانت تنطفئ ويقف المايك.
  static Future<void> keepAwake(bool on) async {
    try {
      await _channel.invokeMethod<void>('awake', on);
    } catch (_) {} // منصة بلا القناة
  }

  // لا توجد قناة (الاختبارات): نترك إضافة المايك تسأل كعادتها
  static Future<bool> _call(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? true;
    } on MissingPluginException {
      return true;
    }
  }
}
