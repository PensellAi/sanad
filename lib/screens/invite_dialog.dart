import 'package:flutter/material.dart';

/// حساب جديد من غير كود دعوة: نسأله مرة واحدة قبل إنشاء ملفه (المقابل: askInvite في index.html).
/// [check] يعيد صاحب الكود، أو null لو الكود غلط.
class InviteDialog extends StatefulWidget {
  final Future<String?> Function(String code) check;
  const InviteDialog({super.key, required this.check});

  @override
  State<InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<InviteDialog> {
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? inviter, error;
    try {
      inviter = await widget.check(RegExp(r'SANAD-[A-Z0-9]{4,12}').firstMatch(_code.text.toUpperCase())?[0] ?? '');
      if (inviter == null) error = 'الكود ده مش صح. انسخ الرابط كله من رسالة صاحبك.';
    } catch (_) {
      error = 'مفيش اتصال بالإنترنت، جرّب تاني.';
    }
    if (!mounted) return;
    if (inviter != null) return Navigator.pop(context, inviter);
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('حد من أصحابك دعاك لسند؟'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('الصق رابط الدعوة اللي بعتهولك هنا، عشان ياخد الـ ١٠ نقط. ده السؤال الوحيد ومش هيتكرر.'),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: 'رابط أو كود الدعوة', errorText: _error, errorMaxLines: 2),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('محدش دعاني، كمّل')),
            FilledButton(onPressed: _busy ? null : _send, child: const Text('احسبله الدعوة')),
          ],
        ),
      );
}
