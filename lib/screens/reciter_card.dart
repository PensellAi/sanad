import 'package:flutter/material.dart';
import '../models/reciter.dart';
import '../models/wird_plan.dart';

/// صوت القارئ في التطبيق والودجت. الاختيار يُحفظ فوراً ويوصل لكل أجهزة الحساب.
class ReciterCard extends StatelessWidget {
  final WirdPlan plan;
  final ValueChanged<WirdPlan> onChanged;
  const ReciterCard({super.key, required this.plan, required this.onChanged});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('صوت القارئ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1B5E4A))),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('reciter${plan.reciter}'),
            initialValue: plan.reciter,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'تحب تسمع مين؟', helperText: 'كلهم مرتّل برواية حفص عن عاصم'),
            items: [for (final r in Reciter.all) DropdownMenuItem(value: r.id, child: Text('الشيخ ${r.name}'))],
            onChanged: (v) => onChanged(plan.copyWith(reciter: v)),
          ),
        ],
      );
}
