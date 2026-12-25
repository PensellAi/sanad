import 'package:flutter/material.dart';
import '../models/quran_meta.dart';
import '../models/wird_source.dart';
import '../services/quran_api_service.dart';

/// «عايز تسمّع حاجة معينة؟»: سورة أو جزء، من آية إلى آية.
class RangePicker extends StatefulWidget {
  final bool loading;
  final Future<void> Function(RangesSource source, {required bool play}) onOpen;
  const RangePicker({super.key, required this.loading, required this.onOpen});

  @override
  State<RangePicker> createState() => _RangePickerState();
}

class _RangePickerState extends State<RangePicker> {
  bool _byJuz = false;
  int _surah = 1, _juz = 30;
  int _from = 1, _to = surahAyahCounts[0];
  Map<int, String> _names = const {};
  List<String> _juzAyahs = const []; // فارغة أثناء التحميل
  bool _juzFailed = false;

  @override
  void initState() {
    super.initState();
    QuranApiService.instance.fetchAllSurahs().then((list) {
      if (mounted) setState(() => _names = {for (final s in list) s.number: s.name});
    });
  }

  int get _count => _byJuz ? _juzAyahs.length : surahAyahCounts[_surah - 1];
  String _surahName(int n) => _names[n] ?? 'سورة رقم $n';
  String _ayahLabel(int n) => _byJuz ? (n <= _juzAyahs.length ? _juzAyahs[n - 1] : '…') : 'آية $n';

  void _selectSurah(int n) => setState(() {
        _byJuz = false;
        _surah = n;
        _from = 1;
        _to = surahAyahCounts[n - 1];
      });

  Future<void> _selectJuz(int n) async {
    setState(() {
      _byJuz = true;
      _juz = n;
      _juzAyahs = const [];
      _juzFailed = false;
      _from = _to = 1;
    });
    try {
      final labels = await QuranApiService.instance.juzAyahLabels(n);
      if (!mounted || !_byJuz || _juz != n) return;
      setState(() {
        _juzAyahs = labels;
        _to = labels.length;
      });
    } catch (_) {
      if (mounted && _byJuz && _juz == n) setState(() => _juzFailed = true);
    }
  }

  Future<void> _pick(String title, int count, int current, String Function(int) label, ValueChanged<int> onPicked) async {
    const itemHeight = 52.0;
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(children: [
          Padding(padding: const EdgeInsets.all(14), child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          Expanded(
            child: ListView.builder(
              controller: ScrollController(initialScrollOffset: (current - 1) * itemHeight),
              itemExtent: itemHeight,
              itemCount: count,
              itemBuilder: (context, i) => ListTile(
                selected: i + 1 == current,
                selectedTileColor: const Color(0xFFE8F2EE),
                title: Text(label(i + 1)),
                onTap: () => Navigator.pop(context, i + 1),
              ),
            ),
          ),
        ]),
      ),
    );
    if (picked != null && mounted) onPicked(picked);
  }

  Widget _field(String title, String value, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: InkWell(
          onTap: onTap,
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: title,
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: const Icon(Icons.arrow_drop_down),
            ),
            child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      );

  void _open({required bool play}) => widget.onOpen(
        RangesSource([_byJuz ? AyahRange.juz(_juz, _from, _to) : AyahRange.surah(_surah, _from, _to)]),
        play: play,
      );

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF1B5E4A);
    final ready = _count > 0 && !widget.loading;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x55C5A059)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('عايز تسمّع أو تسمع حاجة معينة؟', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: green)),
          const SizedBox(height: 10),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('سورة')),
              ButtonSegment(value: true, label: Text('جزء')),
            ],
            selected: {_byJuz},
            showSelectedIcon: false,
            onSelectionChanged: (v) => v.first ? _selectJuz(_juz) : _selectSurah(_surah),
          ),
          if (_byJuz)
            _field('الجزء', 'الجزء $_juz', () => _pick('اختار الجزء', 30, _juz, (n) => 'الجزء $n', _selectJuz))
          else
            _field('السورة', _surahName(_surah),
                () => _pick('اختار السورة', 114, _surah, (n) => '$n. ${_surahName(n)}', _selectSurah)),
          if (_juzFailed && _byJuz)
            TextButton(onPressed: () => _selectJuz(_juz), child: const Text('تعذّر تحميل الجزء. اضغط لإعادة المحاولة'))
          else ...[
            _field('من', _ayahLabel(_from), _count == 0 ? null : () => _pick('من آية', _count, _from, _ayahLabel, (n) => setState(() {
                  _from = n;
                  if (_to < n) _to = n;
                }))),
            _field('إلى', _ayahLabel(_to), _count == 0 ? null : () => _pick('إلى آية', _count, _to, _ayahLabel, (n) => setState(() {
                  _to = n;
                  if (_from > n) _from = n;
                }))),
          ],
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: green),
                onPressed: ready ? () => _open(play: false) : null,
                icon: const Icon(Icons.mic),
                label: const Text('أسمّعها'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: ready ? () => _open(play: true) : null,
                icon: const Icon(Icons.play_arrow),
                label: const Text('شغّلها أسمعها'),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
