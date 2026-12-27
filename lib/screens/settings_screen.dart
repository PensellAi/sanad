import 'package:flutter/material.dart';
import '../models/wird_plan.dart';
import '../services/cloud_service.dart';
import '../services/quran_api_service.dart';
import 'account_card.dart';
import 'broadcast_card.dart';
import 'offline_audio_card.dart';
import 'pin_widget_button.dart';
import 'reciter_card.dart';
import 'reminders_card.dart';

class SettingsScreen extends StatefulWidget {
  final WirdPlan plan;
  final bool signedIn;
  final Future<void> Function(WirdPlan) onSavePlan;
  final ValueChanged<WirdPlan> onQuickSetting;

  const SettingsScreen({
    super.key,
    required this.plan,
    required this.onSavePlan,
    required this.onQuickSetting,
    this.signedIn = false,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late StartMode _mode;
  late int _startJuz;
  late int _startSurah;
  late AudioMode _audioMode;
  late bool _cloudSync;
  List<SurahMeta> _surahs = const [];

  @override
  void initState() {
    super.initState();
    _readPlan();
    _loadSurahs();
  }

  @override
  void didUpdateWidget(SettingsScreen old) {
    super.didUpdateWidget(old);
    // تسجيل الدخول أثناء فتح الشاشة يستبدل الخطة: لا نحفظ فوقها قيماً قديمة.
    final a = old.plan, b = widget.plan;
    if (a.mode != b.mode || a.startJuz != b.startJuz || a.startSurah != b.startSurah ||
        a.audioMode != b.audioMode || a.cloudSyncEnabled != b.cloudSyncEnabled) {
      _readPlan();
    }
  }

  void _readPlan() {
    _mode = widget.plan.mode;
    _startJuz = widget.plan.startJuz;
    _startSurah = widget.plan.startSurah;
    _audioMode = widget.plan.audioMode;
    _cloudSync = widget.plan.cloudSyncEnabled;
  }

  Future<void> _loadSurahs() async {
    final list = await QuranApiService.instance.fetchAllSurahs();
    if (mounted) setState(() => _surahs = list);
  }

  bool get _startChanged =>
      _mode != widget.plan.mode ||
      (_mode == StartMode.juz && _startJuz != widget.plan.startJuz) ||
      (_mode == StartMode.surah && _startSurah != widget.plan.startSurah);

  Future<void> _save({required bool restart}) async {
    var plan = widget.plan.copyWith(
      mode: _mode,
      startJuz: _startJuz,
      startSurah: _startSurah,
      audioMode: _audioMode,
      cloudSyncEnabled: _cloudSync,
    );
    if (restart) {
      plan = plan.copyWith(currentSurah: _startSurah, juzCursor: _startJuz, shortOrderIdx: 0, chunkIdx: 0);
    }
    await widget.onSavePlan(plan);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(restart ? 'تم الحفظ والبدء من نقطة البداية' : 'تم حفظ الإعدادات')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AccountCard(signedIn: widget.signedIn),
        const SizedBox(height: 12),
        if (widget.signedIn && CloudService.instance.isOwner) ...[const BroadcastCard(), const SizedBox(height: 12)],
        RemindersCard(plan: widget.plan, onChanged: widget.onQuickSetting),
        const Divider(height: 28),
        ReciterCard(plan: widget.plan, onChanged: widget.onQuickSetting),
        const Divider(height: 28),
        const PinWidgetButton(),
        const Divider(height: 28),
        OfflineAudioCard(initialJuz: widget.plan.mode == StartMode.juz ? widget.plan.juzCursor : 30),
        const Text('نقطة بداية الحفظ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1B5E4A))),
        const SizedBox(height: 8),
        RadioListTile<StartMode>(
          value: StartMode.shortSurahs,
          groupValue: _mode,
          title: const Text('السور الصغيرة (جزء عمّ)'),
          subtitle: const Text('الإخلاص ← الفلق ← الناس ← ...'),
          onChanged: (v) => setState(() => _mode = v!),
        ),
        RadioListTile<StartMode>(
          value: StartMode.juz,
          groupValue: _mode,
          title: const Text('ابدأ من جزء معين'),
          onChanged: (v) => setState(() => _mode = v!),
        ),
        if (_mode == StartMode.juz)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<int>(
              value: _startJuz,
              decoration: const InputDecoration(labelText: 'اختر رقم الجزء'),
              items: List.generate(30, (i) => DropdownMenuItem(value: i + 1, child: Text('الجزء ${i + 1}'))),
              onChanged: (v) => setState(() => _startJuz = v!),
            ),
          ),
        RadioListTile<StartMode>(
          value: StartMode.surah,
          groupValue: _mode,
          title: const Text('ابدأ من سورة معينة (١١٤ سورة)'),
          onChanged: (v) => setState(() => _mode = v!),
        ),
        if (_mode == StartMode.surah && _surahs.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<int>(
              value: _surahs.any((s) => s.number == _startSurah) ? _startSurah : _surahs.first.number,
              decoration: const InputDecoration(labelText: 'اختر السورة'),
              items: _surahs
                  .map((s) => DropdownMenuItem(value: s.number, child: Text('${s.number}. ${s.name}')))
                  .toList(),
              onChanged: (v) => setState(() => _startSurah = v!),
            ),
          ),
        const Divider(height: 28),
        const Text('وضع تشغيل الصوت والتكرار', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1B5E4A))),
        RadioListTile<AudioMode>(
          value: AudioMode.repeatWird,
          groupValue: _audioMode,
          title: const Text('تشغيل الورد المعروض'),
          subtitle: const Text('ولما يخلص يدخل على اللي بعده، أو يتكرر لو اخترت «كرّر نفس الورد»'),
          onChanged: (v) => setState(() => _audioMode = v!),
        ),
        RadioListTile<AudioMode>(
          value: AudioMode.playMemorized,
          groupValue: _audioMode,
          title: const Text('تشغيل كل ما تم حفظه'),
          subtitle: const Text('مراجعة مستمرة لكل الآيات التي أتممت تسميعها'),
          onChanged: (v) => setState(() => _audioMode = v!),
        ),
        const Divider(height: 28),
        SwitchListTile(
          value: _cloudSync,
          onChanged: (v) => setState(() => _cloudSync = v),
          title: const Text('مزامنة التقدم مع حسابك'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF1B5E4A),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: () => _save(restart: _startChanged),
          child: const Text('حفظ الإعدادات وتحديث الورد'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => _save(restart: true),
          child: const Text('الرجوع لأول نقطة البداية (المحفوظ لا يُمسح)'),
        ),
      ],
    );
  }
}
