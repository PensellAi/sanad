import 'package:flutter/material.dart';
import '../services/audio_service.dart';

/// شريط التنقل بين الأوراد، مشترك بين صفحتي الورد والتسميع.
class WirdNavigation extends StatelessWidget {
  final String label;
  final String place; // «٢ / ٥» داخل السورة أو الاختيار
  final bool isToday;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback onToday;

  const WirdNavigation({
    super.key,
    required this.label,
    required this.place,
    required this.isToday,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
  });

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF1B5E4A);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            FilledButton.tonalIcon(onPressed: onPrev, icon: const Icon(Icons.chevron_right), label: const Text('السابق')),
            Flexible(
              child: Text(
                place.isEmpty ? label : '$label\n$place',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: isToday ? green : const Color(0xFF9C7B37),
                ),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: onNext,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.chevron_left),
              label: const Text('التالي'),
            ),
          ],
        ),
        if (!isToday) ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC5A059), foregroundColor: Colors.white),
            onPressed: onToday,
            icon: const Icon(Icons.bookmark),
            label: const Text('ارجع لورد اليوم', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
        const SizedBox(height: 10),
      ],
    );
  }
}

/// زر التشغيل ومعه اختيار: نكمل بالورد التالي أم نكرر نفس الورد.
class RepeatOneSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const RepeatOneSwitch({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: SanadAudioService.instance.isPlaying,
        builder: (_, playing, __) => SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          value: value,
          onChanged: onChanged,
          secondary: Icon(value ? Icons.repeat_one : Icons.playlist_play, color: const Color(0xFF1B5E4A)),
          title: const Text('كرّر نفس الورد', style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(value
              ? 'الورد ده هيتعاد لحد ما توقفه'
              : playing
                  ? 'لما يخلص هيدخل على الورد اللي بعده'
                  : 'التشغيل بيدخل على الورد اللي بعده لوحده'),
        ),
      );
}
