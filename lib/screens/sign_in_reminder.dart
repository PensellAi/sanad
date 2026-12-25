import 'package:flutter/material.dart';
import '../services/sync_service.dart';

/// زائر حفظ ورداً على الأقل: نذكّره بالتسجيل، ولو أجّل نسأله بعد أسبوع.
class SignInReminder extends StatefulWidget {
  final VoidCallback onSignIn;
  const SignInReminder({super.key, required this.onSignIn});

  @override
  State<SignInReminder> createState() => _SignInReminderState();
}

class _SignInReminderState extends State<SignInReminder> {
  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF1B5E4A);
    if (!SyncService.instance.signInReminderDue) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x88C5A059)),
      ),
      child: Column(children: [
        const Text(
          'ما شاء الله على حفظك! سجّل دخولك عشان ما يضيعش لو غيّرت موبايلك.',
          textAlign: TextAlign.center,
          style: TextStyle(color: green, fontSize: 13, fontWeight: FontWeight.w700),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: green),
            onPressed: widget.onSignIn,
            child: const Text('سجّل دخول'),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () async {
              await SyncService.instance.snoozeSignInReminder();
              if (mounted) setState(() {});
            },
            child: const Text('بعدين'),
          ),
        ]),
      ]),
    );
  }
}
