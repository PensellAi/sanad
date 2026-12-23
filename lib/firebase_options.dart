import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// من google-services.json. هذه معرّفات عامة وليست أسراراً: الحماية في firestore.rules.
class SanadFirebase {
  static const _android = FirebaseOptions(
    apiKey: 'AIzaSyD1Qr84IY7tfu4LMA-Zxo3WK2eZz58KBVs',
    appId: '1:745326629026:android:b0f62b9af4c970d28a07fb',
    messagingSenderId: '745326629026',
    projectId: 'sanadquran-c88e9',
    storageBucket: 'sanadquran-c88e9.firebasestorage.app',
  );

  /// عميل الويب في Google OAuth: يطلبه دخول جوجل ليصدر رمزاً يقبله Firebase.
  static const googleServerClientId =
      '745326629026-sqthnhtbo2sr3i3ke344k6749pu4gsug.apps.googleusercontent.com';

  /// null = المنصة غير مسجلة في مشروع Firebase بعد (iOS)، فيعمل التطبيق محلياً فقط.
  static FirebaseOptions? get options =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? _android : null;
}
