import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// رقم مشروع Sentry (DSN). فارغ = لا يُرسل أي شيء. (المقابل: SENTRY_DSN في index.html)
const sentryDsn = '';

/// يشغّل التطبيق، ويرسل أي خطأ غير متوقع إلى Sentry لو كُتب [sentryDsn].
Future<void> runReported(Future<void> Function() app) async {
  if (sentryDsn.isEmpty) return app();
  var sent = 0;
  await SentryFlutter.init((options) {
    options
      ..dsn = sentryDsn
      ..sendDefaultPii = false
      ..beforeSend = (event, hint) => ++sent > 10 ? null : event; // عطل متكرر عند مستخدم واحد لا يستهلك الباقة
  }, appRunner: app);
}

/// خطأ تعاملنا معه والتطبيق مستمر، لكن نريد أن نعرف به.
void reportError(String where, Object error, [StackTrace? stack]) {
  debugPrint('sanad: $where: $error');
  // انقطاع الإنترنت عند المستخدم ليس عطلاً عندنا
  final text = '$error';
  if (sentryDsn.isEmpty || error is TimeoutException || text.contains('unavailable') || text.contains('SocketException')) return;
  unawaited(Sentry.captureException(error, stackTrace: stack, withScope: (scope) => scope.setTag('where', where)));
}
