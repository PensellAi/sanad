import 'dart:async';
import 'package:flutter/material.dart';
import '../services/audio_store.dart';
import '../services/mushaf.dart';
import '../services/quran_api_service.dart';

/// تنزيل التلاوة على الموبايل للتشغيل بدون إنترنت.
class OfflineAudioCard extends StatefulWidget {
  final int initialJuz;
  const OfflineAudioCard({super.key, required this.initialJuz});

  @override
  State<OfflineAudioCard> createState() => _OfflineAudioCardState();
}

class _OfflineAudioCardState extends State<OfflineAudioCard> {
  static const _wholeQuran = 0;
  final _store = AudioStore.instance;
  late int _choice = widget.initialJuz.clamp(1, 30);

  Future<void> _download() async {
    final messenger = ScaffoldMessenger.of(context);
    final ayahs = [
      if (_choice == _wholeQuran)
        for (var i = 1; i <= 6236; i++) i
      else
        for (final w in await QuranApiService.instance.fetchJuzChunks(_choice)) ...w.globalAyahNumbers,
    ];
    if (ayahs.every(_store.has)) {
      messenger.showSnackBar(const SnackBar(content: Text('ده نازل على موبايلك بالفعل')));
      return;
    }
    _cancelled = false;
    unawaited(MushafFonts.instance.keepReady(ayahs)); // وصفحات المصحف معاها
    final ok = await _store.downloadAll(ayahs);
    if (_cancelled) return;
    messenger.showSnackBar(SnackBar(
      content: Text(ok ? 'تم! التلاوة نزلت وهتشتغل من غير نت' : 'التنزيل وقف. اتأكد من النت والمساحة وجرّب تاني، وهيكمل من مكانه'),
    ));
  }

  bool _cancelled = false;

  Future<void> _delete() async {
    final mb = (await _store.sizeInBytes()) / 1e6;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تمسح التلاوة من الموبايل؟'),
        content: Text('هتوفر ${mb.toStringAsFixed(0)} ميجا. حفظك ونقاطك مش هيتأثروا.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('امسح')),
        ],
      ),
    );
    if (ok == true) await _store.deleteAll();
  }

  @override
  Widget build(BuildContext context) => Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ListenableBuilder(
            listenable: Listenable.merge([_store.download, _store.savedCount]),
            builder: (context, _) {
              final job = _store.download.value;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('التشغيل من غير نت', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1B5E4A))),
                  const SizedBox(height: 4),
                  Text(
                    'أورادك الجاية بتنزل لوحدها. ولو عايز أكتر، نزّل جزء كامل. على موبايلك دلوقتي ${_store.savedCount.value} آية بصوت الشيخ ${_store.reciter.name}.',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF5F7069)),
                  ),
                  const SizedBox(height: 10),
                  if (job != null) ...[
                    LinearProgressIndicator(value: job.done / job.total, minHeight: 8, borderRadius: BorderRadius.circular(99)),
                    const SizedBox(height: 6),
                    Text('نزل ${job.done} من ${job.total} آية. سيب التطبيق مفتوح.', style: const TextStyle(fontSize: 12)),
                    TextButton(
                      onPressed: () {
                        _cancelled = true;
                        _store.cancel();
                      },
                      child: const Text('إيقاف التنزيل'),
                    ),
                  ] else ...[
                    DropdownButtonFormField<int>(
                      initialValue: _choice,
                      isExpanded: true,
                      items: [
                        for (var j = 30; j >= 1; j--) DropdownMenuItem(value: j, child: Text('الجزء $j (حوالي ${30 * _store.reciter.saveBitrate ~/ 64} ميجا)')),
                        DropdownMenuItem(value: _wholeQuran, child: Text('المصحف كله (حوالي ${860 * _store.reciter.saveBitrate ~/ 64} ميجا)')),
                      ],
                      onChanged: (v) => setState(() => _choice = v!),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(onPressed: _download, icon: const Icon(Icons.download), label: const Text('نزّل التلاوة')),
                    if (_store.savedCount.value > 0)
                      TextButton(onPressed: _delete, child: const Text('امسح التلاوة من الموبايل')),
                  ],
                ],
              );
            },
          ),
        ),
      );
}
