import 'package:flutter/material.dart';
import '../models/widget_theme.dart';
import '../models/wird_plan.dart';
import '../services/sync_service.dart';
import '../widgets/mushaf_reader.dart';
import 'pin_widget_button.dart';
import 'wird_navigation.dart';

class HomeScreen extends StatelessWidget {
  final WirdPlan plan;
  final String pointsNote;
  final DailyWird wird;
  final bool loading;
  final WirdNavigation nav;
  final VoidCallback onTogglePlay;
  final bool repeatOne;
  final ValueChanged<bool> onRepeatOne;
  final ValueChanged<AudioMode> onAudioMode;
  final VoidCallback onOpenRecitation;
  final ValueChanged<WidgetTheme> onPickTheme;

  const HomeScreen({
    super.key,
    required this.plan,
    this.pointsNote = '',
    required this.wird,
    required this.onAudioMode,
    required this.onOpenRecitation,
    required this.onPickTheme,
    required this.nav,
    required this.onTogglePlay,
    required this.repeatOne,
    required this.onRepeatOne,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = plan.widgetTheme;
    final nextTheme = WidgetTheme.values.elementAtOrNull(plan.unlockedTheme.index + 1);

    return LayoutBuilder(builder: (context, screen) => ListView(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 16),
      children: [
        MushafReader(
          height: MushafReader.heightFor(screen),
          wird: wird,
          nav: nav,
          theme: theme,
          loading: loading,
          onTogglePlay: onTogglePlay,
          repeatOne: repeatOne,
          onRepeatOne: onRepeatOne,
          audioMode: plan.audioMode,
          onAudioMode: onAudioMode,
          onMemorized: onOpenRecitation,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 16, 10, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _below(theme, nextTheme)),
        ),
      ],
    ));
  }

  List<Widget> _below(WidgetTheme theme, WidgetTheme? nextTheme) => [
        nav,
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
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.cloud_done_outlined, size: 17, color: Color(0xFF1B5E4A)),
          const SizedBox(width: 4),
          Text(
            plan.cloudSyncEnabled && SyncService.instance.ownerUid.isNotEmpty ? 'متزامن' : 'محلي',
            style: const TextStyle(fontSize: 11, color: Color(0xFF1B5E4A)),
          ),
        ]),
        RepeatOneSwitch(value: repeatOne, onChanged: onRepeatOne),
        const PinWidgetButton(),
        const SizedBox(height: 10),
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
      ];
}
