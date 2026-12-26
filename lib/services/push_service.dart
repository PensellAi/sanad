import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cloud_service.dart';
import 'error_reporter.dart';

/// رسائل صاحب التطبيق للمسجّلين. الزائر لا يأخذ رقم إشعارات من جوجل أصلاً (auto_init مقفول في AndroidManifest).
class PushService {
  PushService._();
  static final instance = PushService._();

  static const _topic = 'members'; // نفس الاسم في tools/send_notifications.mjs
  static const _key = 'sanad_push_token';
  bool _busy = false;

  Future<void> syncMembership() async {
    if (!CloudService.instance.available || _busy) return;
    _busy = true;
    try {
      final prefs = await SharedPreferences.getInstance(), messaging = FirebaseMessaging.instance;
      final joined = prefs.getString(_key);
      if (CloudService.instance.user != null) {
        final token = await messaging.getToken();
        if (token == null || token == joined) return;
        await messaging.subscribeToTopic(_topic);
        await prefs.setString(_key, token);
      } else if (joined != null) {
        await messaging.deleteToken();
        await prefs.remove(_key);
      }
    } catch (e) {
      reportError('push membership waiting', e); // بدون إنترنت: نحاول مع الفتح القادم
    } finally {
      _busy = false;
    }
  }

  /// الرسالة والتطبيق مفتوح، أو عند الضغط على إشعارها.
  void listen(void Function(String title, String body) show) {
    if (!CloudService.instance.available) return;
    void handle(RemoteMessage? m) {
      final n = m?.notification;
      if (n != null) show(n.title ?? 'سند', n.body ?? '');
    }

    FirebaseMessaging.onMessage.listen(handle);
    FirebaseMessaging.onMessageOpenedApp.listen(handle);
    FirebaseMessaging.instance.getInitialMessage().then(handle, onError: (_) {});
  }
}
