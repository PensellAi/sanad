import 'package:flutter/material.dart';

class InsightsScreen extends StatelessWidget {
  final int ayahsMemorized;
  final int surahsCompleted;
  final int linesCompleted;
  final int streakDays;
  final int monthAyahs;
  final int sharesCount;

  const InsightsScreen({
    super.key,
    required this.ayahsMemorized,
    required this.surahsCompleted,
    required this.linesCompleted,
    required this.streakDays,
    required this.monthAyahs,
    required this.sharesCount,
  });

  @override
  Widget build(BuildContext context) {
    final quranPct = (ayahsMemorized / 6236.0) * 100.0;
    final juzCompleted = ayahsMemorized ~/ 208;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF1B5E4A),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('نسبة حفظك من المصحف كامل', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 4),
              Text(
                '${quranPct.toStringAsFixed(2)}٪',
                style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: (quranPct / 100.0).clamp(0.02, 1.0),
                minHeight: 8,
                borderRadius: BorderRadius.circular(99),
                color: const Color(0xFFC5A059),
                backgroundColor: Colors.white24,
              ),
              const SizedBox(height: 10),
              const Text(
                '«أَحَبُّ الأَعْمَالِ إِلَى اللَّهِ أَدْوَمُهَا وَإِنْ قَلَّ»',
                style: TextStyle(color: Color(0xFFF7F1E3), fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.5,
          children: [
            _tile('الآيات المحفوظة', '$ayahsMemorized', 'من ٦٢٣٦'),
            _tile('السور المكتملة', '$surahsCompleted', 'من ١١٤'),
            _tile('الأجزاء المكتملة', '$juzCompleted', 'من ٣٠'),
            _tile('الأسطر المُنجَزة', '$linesCompleted', 'سلسلة: $streakDays يوم'),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          color: const Color(0xFFF7F1E3),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ListTile(
            title: const Text('إنجاز الشهر والمشاركات', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B5E4A))),
            subtitle: Text('حفظت هذا الشهر $monthAyahs آية · مشاركات الدعوة: $sharesCount'),
          ),
        ),
      ],
    );
  }

  Widget _tile(String label, String value, String sub) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x44C5A059)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF5F7069), fontWeight: FontWeight.bold)),
          Text(value, style: const TextStyle(fontSize: 22, color: Color(0xFF1B5E4A), fontWeight: FontWeight.w800)),
          Text(sub, style: const TextStyle(fontSize: 10, color: Color(0xFF5F7069))),
        ],
      ),
    );
  }
}
