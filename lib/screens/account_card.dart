import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/cloud_service.dart';
import '../services/error_reporter.dart';
import '../services/sync_service.dart';

/// بطاقة الحساب في الإعدادات: نفس حساب نسخة الويب.
class AccountCard extends StatefulWidget {
  final bool signedIn;
  const AccountCard({super.key, required this.signedIn});

  @override
  State<AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<AccountCard> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _invite = TextEditingController(text: SyncService.instance.invite);
  bool _busy = false, _emailForm = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _invite.dispose();
    super.dispose();
  }

  static String? _message(Object e) {
    if (e is GoogleSignInException) {
      // أندرويد يعيد "canceled" أيضاً لو بصمة مفتاح التوقيع (SHA-1) غير مسجلة في Firebase
      return e.code == GoogleSignInExceptionCode.canceled
          ? 'الدخول بجوجل لم يكتمل. لو تكرر من غير ما تلغيه، استخدم الإيميل مؤقتاً.'
          : 'تعذّر الدخول بجوجل (${e.code.name}).';
    }
    if (e is FirebaseAuthException) {
      return switch (e.code) {
        'network-request-failed' => 'مفيش اتصال بالإنترنت.',
        'email-already-in-use' => 'الإيميل ده ليه حساب بالفعل. لو دخلت بيه قبل كده بجوجل، ادخل من زرار جوجل.',
        'weak-password' => 'كلمة المرور لازم تكون ٦ أحرف على الأقل.',
        'invalid-email' => 'اكتب إيميل صحيح.',
        'too-many-requests' => 'محاولات كتير. استنى شوية وجرّب تاني.',
        'wrong-password' || 'user-not-found' || 'invalid-credential' => 'الإيميل أو كلمة المرور مش صح. لو حسابك بجوجل، ادخل من زرار جوجل.',
        _ => 'تعذّر الدخول (${e.code}).',
      };
    }
    return 'حصلت مشكلة، جرّب تاني.';
  }

  Future<void> _run(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    CloudService.instance.inviteCode =
        RegExp(r'SANAD-[A-Z0-9]{4,12}').firstMatch(_invite.text.toUpperCase())?[0] ?? '';
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      debugPrint('sanad: sign-in failed: $e'); // كلمة مرور خطأ أو إلغاء: ليس عطلاً
      messenger.showSnackBar(SnackBar(content: Text(_message(e)!)));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _deleteAccount() async {
    final cloud = CloudService.instance, uid = cloud.user!.uid;
    final messenger = ScaffoldMessenger.of(context);
    var password = '';
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الحساب نهائياً؟'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('هيتمسح حسابك، وتقدمك في الحفظ، ونقاطك، واسمك من الترتيب. مش هنقدر نرجّعهم بعد كده.'),
            const SizedBox(height: 10),
            if (cloud.usesPassword)
              TextField(
                obscureText: true,
                textDirection: TextDirection.ltr,
                onChanged: (v) => password = v,
                decoration: const InputDecoration(labelText: 'اكتب كلمة المرور للتأكيد'),
              )
            else
              const Text('هنطلب منك تختار حساب جوجل تاني للتأكيد إنه إنت.'),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('احذف حسابي'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    if (cloud.usesPassword && password.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('اكتب كلمة المرور عشان نتأكد إنه إنت')));
      return;
    }
    setState(() => _busy = true);
    try {
      await cloud.deleteAccount(password: password);
      await SyncService.instance.forget(uid);
      messenger.showSnackBar(const SnackBar(content: Text('تم حذف حسابك وبياناته')));
    } catch (e) {
      reportError('account deletion failed', e);
      messenger.showSnackBar(SnackBar(
        content: Text(e is FirebaseAuthException && e.code == 'user-mismatch'
            ? 'اختار نفس حساب جوجل اللي داخل بيه.'
            : 'الحذف ما اكتملش. ${_message(e)}'),
      ));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _forgotPassword() async {
    final messenger = ScaffoldMessenger.of(context), email = _email.text.trim();
    if (email.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('اكتب إيميلك الأول، وبعدها اضغط «نسيت كلمة المرور»')));
      return;
    }
    await _run(() async {
      await CloudService.instance.resetPassword(email);
      messenger.showSnackBar(const SnackBar(content: Text('لو الإيميل ده ليه حساب، هيوصلك رابط تختار منه كلمة مرور جديدة. بص في الـ Spam كمان.')));
    });
  }

  Future<void> _withEmail(Future<void> Function(String, String) action) async {
    final email = _email.text.trim(), password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب الإيميل وكلمة المرور')));
      return;
    }
    await _run(() => action(email, password));
  }

  @override
  Widget build(BuildContext context) {
    final cloud = CloudService.instance;
    const green = Color(0xFF1B5E4A);
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x55C5A059)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('حسابك', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: green)),
          const SizedBox(height: 6),
          if (!cloud.available)
            const Text('تسجيل الدخول غير متاح على الجهاز ده حالياً. تقدمك محفوظ على الجهاز.')
          else if (widget.signedIn) ...[
            Text('متصل: ${cloud.user?.email ?? cloud.user?.displayName ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _busy ? null : () => _run(cloud.signOut), child: const Text('تسجيل الخروج')),
            TextButton(
              onPressed: _busy ? null : _deleteAccount,
              style: TextButton.styleFrom(foregroundColor: const Color(0xFFB3261E)),
              child: const Text('حذف الحساب وكل بياناته'),
            ),
          ] else ...[
            const Text('سجّل دخولك بنفس حساب الموقع عشان تقدمك ونقاطك يفضلوا معاك، وتدخل الترتيب.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF5F7069))),
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: green),
              onPressed: _busy ? null : () => _run(cloud.signInWithGoogle),
              child: const Text('الدخول بحساب جوجل'),
            ),
            TextButton(
              onPressed: () => setState(() => _emailForm = !_emailForm),
              child: const Text('أو ادخل بإيميل وكلمة مرور'),
            ),
            if (_emailForm) ...[
            const Text(
              'دي كلمة مرور خاصة بسند، مش كلمة مرور الجيميل بتاعك.\nأول مرة؟ اختار كلمة جديدة واضغط «حساب جديد».',
              style: TextStyle(fontSize: 12.5, height: 1.6, color: Color(0xFF9C7B37), fontWeight: FontWeight.w700),
            ),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'الإيميل', isDense: true),
            ),
            TextField(
              controller: _password,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'كلمة مرور سند (٦ أحرف على الأقل)', isDense: true),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _withEmail(cloud.signInWithEmail), child: const Text('دخول'))),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _withEmail(cloud.signUpWithEmail), child: const Text('حساب جديد'))),
            ]),
            TextButton(onPressed: _busy ? null : _forgotPassword, child: const Text('نسيت كلمة المرور؟')),
            ],
            TextField(
              controller: _invite,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'كود أو رابط دعوة صديق (اختياري)',
                helperText: 'للحساب الجديد فقط: صديقك ياخد ١٠ نقط',
                isDense: true,
              ),
            ),
          ],
          TextButton(
            onPressed: () => launchUrl(Uri.parse('https://pensellai.github.io/sanad/privacy.html'), mode: LaunchMode.externalApplication),
            child: const Text('سياسة الخصوصية', style: TextStyle(fontSize: 12)),
          ),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator()),
        ],
      ),
    );
  }
}
