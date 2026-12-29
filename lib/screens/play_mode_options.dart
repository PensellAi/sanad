import 'package:flutter/material.dart';
import '../models/wird_plan.dart';

/// زرار التشغيل يشغّل إيه: نفس الاختيارات في إعدادات التشغيل وفي صفحة الإعدادات.
class PlayModeOptions extends StatelessWidget {
  final AudioMode value;
  final ValueChanged<AudioMode> onChanged;
  const PlayModeOptions({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (mode, label) in const [
          (AudioMode.repeatOne, 'كرّر نفس الورد'),
          (AudioMode.repeatWird, 'الورد المعروض، ويكمّل على اللي بعده'),
          (AudioMode.playMemorized, 'كل اللي حفظته'),
        ])
          RadioListTile<AudioMode>(
            contentPadding: EdgeInsets.zero,
            value: mode,
            groupValue: value,
            onChanged: (v) => onChanged(v!),
            title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          ),
      ]);
}
