import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/reminders.dart';

/// الإشعارات مقفولة من الموبايل: نقول له في الصفحة الأولى، ولو أجّل نسأله بعد أسبوعين (المقابل: pushReminder في index.html).
class NotificationsOffBanner extends StatefulWidget {
  const NotificationsOffBanner({super.key});

  @override
  State<NotificationsOffBanner> createState() => _NotificationsOffBannerState();
}

class _NotificationsOffBannerState extends State<NotificationsOffBanner> with WidgetsBindingObserver {
  static const _key = 'sanad_push_later';
  bool _show = false;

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
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final allowed = await ReminderService.instance.allowed();
    final later = (await SharedPreferences.getInstance()).getInt(_key) ?? 0;
    final show = !allowed && DateTime.now().millisecondsSinceEpoch - later > const Duration(days: 14).inMilliseconds;
    if (mounted && show != _show) setState(() => _show = show);
  }

  Future<void> _later() async {
    setState(() => _show = false);
    await (await SharedPreferences.getInstance()).setInt(_key, DateTime.now().millisecondsSinceEpoch);
  }

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF1B5E4A);
    if (!_show) return const SizedBox.shrink();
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
          'الإشعارات مقفولة، فمش هنقدر نفكّرك بوردك.',
          textAlign: TextAlign.center,
          style: TextStyle(color: green, fontSize: 13, fontWeight: FontWeight.w700),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: green),
            onPressed: ReminderService.instance.openSettings,
            child: const Text('شغّلها'),
          ),
          const SizedBox(width: 8),
          TextButton(onPressed: _later, child: const Text('بعدين')),
        ]),
      ]),
    );
  }
}
