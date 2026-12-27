import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import '../models/widget_theme.dart';
import '../models/wird_plan.dart';
import '../services/audio_service.dart';
import '../services/sync_service.dart';
import 'wird_navigation.dart';

class HomeScreen extends StatelessWidget {
  final WirdPlan plan;
  final String pointsNote;
  final DailyWird wird;
  final bool loading;
  final bool isMemorizedWird;
  final WirdNavigation nav;
  final VoidCallback onTogglePlay;
  final bool repeatOne;
  final ValueChanged<bool> onRepeatOne;
  final VoidCallback onOpenRecitation;
  final ValueChanged<WidgetTheme> onPickTheme;

  const HomeScreen({
    super.key,
    required this.plan,
    this.pointsNote = '',
    required this.wird,
    required this.onOpenRecitation,
    required this.onPickTheme,
    required this.nav,
    required this.onTogglePlay,
    required this.repeatOne,
    required this.onRepeatOne,
    this.loading = false,
    this.isMemorizedWird = false,
  });

  Future<void> _pinWidget(BuildContext context) async {
    try {
      final supported = await HomeWidget.isRequestPinWidgetSupported();
      if (supported == true) {
        await HomeWidget.requestPinWidget(
          qualifiedAndroidName: 'com.sanad.app.sanad.SanadWidgetProvider',
        );
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اضغط ضغطة طويلة على الشاشة الرئيسية ← Widgets ← سند')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لإضافة الودجت: ضغطة طويلة على الشاشة الرئيسية ← Widgets ← سند')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = plan.widgetTheme;
    final nextTheme = WidgetTheme.values.elementAtOrNull(plan.unlockedTheme.index + 1);

    final audioLabel = nav.isToday && plan.audioMode == AudioMode.playMemorized && plan.memorizedGlobalAyahs.isNotEmpty
        ? 'تشغيل المحفوظ'
        : 'تشغيل';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (loading)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(color: Color(0xFF1B5E4A), backgroundColor: Color(0xFFE8F2EE)),
          ),
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF7F1E3),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x55C5A059)),
          ),
          child: const Text(
            '«الدال على الخير كفاعله» — شارك سند واحصل على ١٠ نقاط لكل صديق يدخل عبر رابطك',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1B5E4A)),
          ),
        ),
        nav,
        // بطاقة الورد
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: theme.background,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: theme.border, width: 1.4),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1B5E4A).withValues(alpha: 0.10),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    wird.surahTitle,
                    style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  Row(
                    children: [
                      Icon(Icons.cloud_done_outlined, size: 17, color: theme.accent),
                      const SizedBox(width: 4),
                      Text(
                        plan.cloudSyncEnabled && SyncService.instance.ownerUid.isNotEmpty ? 'متزامن' : 'محلي',
                        style: TextStyle(fontSize: 11, color: theme.accent),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(color: Color(0x33C5A059), height: 22),
              if (wird.showBasmalah) ...[
                Text(
                  WirdRepository.basmalahText,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: 'Amiri', fontSize: 20, fontWeight: FontWeight.w700, color: theme.accent),
                ),
                const SizedBox(height: 10),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Text(
                  wird.displayText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                    height: 1.9,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1B5E4A),
                        side: BorderSide(color: theme.border),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: onOpenRecitation,
                      icon: const Icon(Icons.mic),
                      label: Text(
                        isMemorizedWird ? 'راجع وسمّع' : 'حفظتها',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ValueListenableBuilder<bool>(
                    valueListenable: SanadAudioService.instance.isPlaying,
                    builder: (_, playing, __) {
                      return OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF1B5E4A),
                          side: BorderSide(color: theme.border, width: 1.4),
                          backgroundColor: playing ? const Color(0xFFE8F2EE) : const Color(0xFFF7F1E3),
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                        ),
                        onPressed: onTogglePlay,
                        icon: Icon(playing ? Icons.stop : Icons.play_arrow),
                        label: Text(playing ? 'إيقاف' : audioLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        RepeatOneSwitch(value: repeatOne, onChanged: onRepeatOne),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF7F1E3),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x55C5A059)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                nextTheme == null
                    ? 'إجمالي نقاطك ${plan.totalPoints} — فتحت كل أشكال الودجت، ما شاء الله!'
                    : 'إجمالي نقاطك ${plan.totalPoints} — باقي ${nextTheme.requiredPoints - plan.totalPoints} نقطة وتفتح شكل «${nextTheme.label}»',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF1B5E4A)),
              ),
              if (pointsNote.isNotEmpty)
                Text(pointsNote, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF9C7B37))),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 2,
                children: [
                  for (final t in WidgetTheme.values)
                    ChoiceChip(
                      avatar: t.index > plan.unlockedTheme.index
                          ? const Icon(Icons.lock_outline, size: 15)
                          : CircleAvatar(backgroundColor: t.background),
                      label: Text(
                        t.index > plan.unlockedTheme.index ? '${t.label} · ${t.requiredPoints}' : t.label,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      showCheckmark: false,
                      selected: t == theme,
                      onSelected: t.index > plan.unlockedTheme.index ? null : (_) => onPickTheme(t),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          onPressed: () => _pinWidget(context),
          icon: const Icon(Icons.add_to_home_screen),
          label: const Text('تثبيت الودجت على الشاشة الرئيسية'),
        ),
      ],
    );
  }
}
