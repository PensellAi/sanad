import 'package:flutter/material.dart';
import '../models/wird_plan.dart';
import '../services/reminders.dart';

/// التذكير بالورد والاختبار المفاجئ. الاختيار يُحفظ فوراً من غير زرار الحفظ.
class RemindersCard extends StatefulWidget {
  final WirdPlan plan;
  final ValueChanged<WirdPlan> onChanged;
  const RemindersCard({super.key, required this.plan, required this.onChanged});

  @override
  State<RemindersCard> createState() => _RemindersCardState();
}

class _RemindersCardState extends State<RemindersCard> with WidgetsBindingObserver {
  bool _allowed = true;
  bool _limited = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check(); // رجع من إعدادات الموبايل
  }

  Future<void> _check() async {
    final allowed = await ReminderService.instance.allowed();
    final limited = await ReminderService.instance.batteryLimited();
    if (mounted) {
      setState(() {
        _allowed = allowed;
        _limited = limited;
      });
    }
  }

  Widget _hour(String label, int value, WirdPlan Function(int?) change) => DropdownButtonFormField<int>(
        key: ValueKey('$label$value'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final e in WirdPlan.quizHours.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) => widget.onChanged(change(v)),
      );

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF1B5E4A);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('الإشعارات والاختبار المفاجئ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: green)),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: ValueKey('remind${widget.plan.remindHour}'),
          initialValue: widget.plan.remindHour,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'نفكّرك بوردك إمتى؟'),
          items: [for (final e in WirdPlan.remindHours.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => widget.onChanged(widget.plan.copyWith(remindHour: v)),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('quiz${widget.plan.quizFreq}'),
          initialValue: widget.plan.quizFreq,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'نختبرك في محفوظك كل قد إيه؟',
            helperText: 'أول ما تفتح سند بعد الميعاد يبدأ الاختبار على طول، بحاجة عشوائية من اللي حفظته',
            helperMaxLines: 2,
          ),
          items: [for (final e in WirdPlan.quizFreqs.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => widget.onChanged(widget.plan.copyWith(quizFreq: v)),
        ),
        if (widget.plan.quizFreq != 'off') ...[
          const SizedBox(height: 12),
          _hour(widget.plan.quizFreq == 'twice' ? 'الاختبار الأول الساعة كام؟' : 'نختبرك الساعة كام؟', widget.plan.quizHour, (v) => widget.plan.copyWith(quizHour: v)),
        ],
        if (widget.plan.quizFreq == 'twice') ...[
          const SizedBox(height: 12),
          _hour('الاختبار التاني الساعة كام؟', widget.plan.quizHour2, (v) => widget.plan.copyWith(quizHour2: v)),
        ],
        const SizedBox(height: 8),
        if (_allowed) ...[
          TextButton(onPressed: ReminderService.instance.test, child: const Text('ابعتلي إشعار تجربة دلوقتي')),
          if (_limited) ...[
            const Text(
              'لو الإشعارات مش بتوصلك والتطبيق مقفول، يبقى توفير البطارية موقفها. من صفحة سند في إعدادات الموبايل: '
              'افتح «البطارية» واختار «غير مقيّد»، ولو لقيت «التشغيل التلقائي» شغّله.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.6),
            ),
            TextButton(onPressed: ReminderService.instance.openAppInfo, child: const Text('افتح صفحة سند في الإعدادات')),
          ],
        ] else ...[
          const Text(
            'الإشعارات مقفولة لسند من إعدادات موبايلك، ومش هتوصلك.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFB3261E), fontSize: 13, fontWeight: FontWeight.w700),
          ),
          TextButton(onPressed: ReminderService.instance.openSettings, child: const Text('افتح الإعدادات وشغّلها')),
        ],
      ],
    );
  }
}
