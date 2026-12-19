/// خدمة الحساب الاختياري (Google Sign-In / Gmail) مع Cloud Firestore
/// يوصى بـ Google Sign-In بدلاً من OTP SMS لأنه مجاني بدون رسوم رسائل ويعمل بنقرة واحدة على Android وiOS.
/// لتفعيلها فعلياً: أضف google_sign_in و firebase_auth وملف google-services.json من Firebase Console.
class AuthAccount {
  final String uid;
  final String email;
  final String displayName;
  final bool isGuest;

  const AuthAccount({
    required this.uid,
    required this.email,
    required this.displayName,
    this.isGuest = false,
  });

  static const guest = AuthAccount(
    uid: 'local_guest',
    email: '',
    displayName: 'زائر',
    isGuest: true,
  );
}

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  AuthAccount current = AuthAccount.guest;

  /// دمج التقدم المحلي مع السحابي في Firestore عند تسجيل الدخول بجيميل
  /// users/{uid}/progress -> { ayahsMemorized, surahsCompleted, chunkIdx, currentSurah, streakDays, updatedAt }
  Future<AuthAccount> signInWithGooglePlaceholder(String email) async {
    current = AuthAccount(
      uid: 'google_${email.hashCode.abs()}',
      email: email,
      displayName: email.split('@').first,
      isGuest: false,
    );
    return current;
  }

  Future<void> signOut() async {
    current = AuthAccount.guest;
  }
}
