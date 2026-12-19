import 'package:flutter/material.dart';
import '../models/wird_plan.dart';

class SettingsScreen extends StatefulWidget {
  final WirdPlan plan;
  final Future<void> Function(WirdPlan) onSavePlan;

  const SettingsScreen({
    super.key,
    required this.plan,
    required this.onSavePlan,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late StartMode _mode;
  late int _startJuz;
  late int _startSurah;
  late bool _cloudSync;

  @override
  void initState() {
    super.initState();
    _mode = widget.plan.mode;
    _startJuz = widget.plan.startJuz;
    _startSurah = widget.plan.startSurah;
    _cloudSync = widget.plan.cloudSyncEnabled;
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'نقطة بداية الحفظ (بالترتيب)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1B5E4A)),
        ),
        const SizedBox(height: 10),
        RadioListTile<StartMode>(
          value: StartMode.shortSurahs,
          groupValue: _mode,
          title: const Text('السور الصغيرة (جزء عمّ)'),
          subtitle: const Text('مثالي للبداية السريعة بأربع سطور قصيرة متدرجة'),
          onChanged: (v) => setState(() => _mode = v!),
        ),
        RadioListTile<StartMode>(
          value: StartMode.juz,
          groupValue: _mode,
          title: const Text('ابدأ من جزء معين'),
          subtitle: const Text('اختر أي جزء من ١ إلى ٣٠ بالترتيب'),
          onChanged: (v) => setState(() => _mode = v!),
        ),
        if (_mode == StartMode.juz)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<int>(
              value: _startJuz,
              decoration: const InputDecoration(labelText: 'اختر رقم الجزء'),
              items: List.generate(
                30,
                (i) => DropdownMenuItem(value: i + 1, child: Text('الجزء ${i + 1}')),
              ),
              onChanged: (v) => setState(() => _startJuz = v!),
            ),
          ),
        RadioListTile<StartMode>(
          value: StartMode.surah,
          groupValue: _mode,
          title: const Text('ابدأ من سورة معينة'),
          subtitle: const Text('اختر السورة التي تريد البدء منها'),
          onChanged: (v) => setState(() => _mode = v!),
        ),
        if (_mode == StartMode.surah)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<int>(
              value: _startSurah,
              decoration: const InputDecoration(labelText: 'اختر السورة'),
              items: WirdRepository.surahNames.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text('${e.key}. سورة ${e.value}')))
                  .toList(),
              onChanged: (v) => setState(() => _startSurah = v!),
            ),
          ),
        const Divider(height: 28),
        SwitchListTile(
          value: _cloudSync,
          onChanged: (v) => setState(() => _cloudSync = v),
          title: const Text('مزامنة سحابية (Cloud Firestore)'),
          subtitle: const Text('يحفظ تقدمك وإعداداتك تلقائياً عند الاتصال'),
        ),
        const SizedBox(height: 18),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF1B5E4A),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: () async {
            await widget.onSavePlan(
              widget.plan.copyWith(
                mode: _mode,
                startJuz: _startJuz,
                startSurah: _startSurah,
                stepIndex: 0,
                cloudSyncEnabled: _cloudSync,
              ),
            );
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم حفظ نقطة البداية وتحديث الودجت')),
            );
          },
          child: const Text('حفظ الإعدادات وتحديث الورد'),
        ),
      ],
    );
  }
}
