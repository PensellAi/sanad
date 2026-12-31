import 'dart:math' show max, min;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/quran_meta.dart';
import '../services/leaderboard_service.dart';
import '../services/mushaf.dart';

class InsightsScreen extends StatelessWidget {
  final List<int> memorized; // أرقام الآيات المحفوظة: كل أرقام الحفظ منها، لا من عدّادات
  final int streakDays;
  final int monthAyahs;
  final int sharesCount;
  final List<int> weekWirds; // من السبت للجمعة
  final int monthPoints;
  final int totalPoints;
  final String pointsNote;
  final String refCode;

  final bool signedIn;
  const InsightsScreen({
    this.signedIn = true,
    super.key,
    required this.memorized,
    required this.streakDays,
    required this.monthAyahs,
    required this.sharesCount,
    required this.weekWirds,
    required this.monthPoints,
    required this.totalPoints,
    required this.pointsNote,
    required this.refCode,
  });

  @override
  Widget build(BuildContext context) =>
      FutureBuilder(future: Mushaf.load(), initialData: Mushaf.instance, builder: (context, s) => _page(context, s.data));

  Widget _page(BuildContext context, Mushaf? mushaf) {
    final ayahsMemorized = memorized.toSet().length;
    final measured = mushaf?.memorized(memorized);
    final quranPct = measured?.$2 ?? 0;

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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(child: Text('نسبة حفظك من المصحف كامل', style: TextStyle(color: Colors.white70, fontSize: 12))),
                  Text('$streakDays يوم متواصل', style: const TextStyle(color: Color(0xFFF7F1E3), fontSize: 12, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                measured == null ? '…' : '${((quranPct * 100 + 1e-6).floor() / 100).toStringAsFixed(2)}٪',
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
            _tile('السور المكتملة', '${countCompletedSurahs(memorized)}', 'من ١١٤'),
            _tile('الأجزاء المكتملة', '${countCompletedJuz(memorized)}', 'من ٣٠'),
            _tile('الأسطر المحفوظة', '${measured?.$1 ?? '…'}', 'من سطور المصحف'),
          ],
        ),
        const SizedBox(height: 12),
        _card('نقاطك', '$monthPoints الشهر ده', [
          Text('إجمالي نقاطك من أول ما بدأت: $totalPoints', style: _body),
          if (pointsNote.isNotEmpty)
            Text(pointsNote, style: const TextStyle(fontSize: 12, color: Color(0xFF9C7B37), fontWeight: FontWeight.w700)),
        ]),
        _card('إنجاز الأسبوع', '${weekWirds.fold(0, (a, b) => a + b)} ورد', [_weekBars()]),
        _card('إنجاز الشهر', '${min(monthAyahs, ayahsMemorized)} آية', [
          const Text('لو كملت بمعدل وردك اليومي، تقدر تختم حوالي ٩٠–١٠٠ سطر كل شهر بثبات من غير ضغط.', style: _body),
        ]),
        _card('شارك سند مع عيلتك وأصحابك', '$sharesCount سجّلوا', [
          const Text('«الدال على الخير كفاعله» — ليك ١٠ نقاط لكل صديق يسجّل من رابطك.', style: _body),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () {
              if (!signedIn) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('سجّل دخولك الأول من الإعدادات، عشان الـ ١٠ نقط تتحسبلك')));
                return;
              }
              Clipboard.setData(ClipboardData(text: LeaderboardService.buildInviteLink(refCode)));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ رابط الدعوة، ابعته لأصحابك')));
            },
            icon: const Icon(Icons.share, size: 16),
            label: const Text('نسخ رابط الدعوة'),
          ),
        ]),
      ],
    );
  }

  static const _body = TextStyle(fontSize: 12, color: Color(0xFF5F7069), height: 1.6);

  Widget _card(String title, String badge, List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0x44C5A059)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1B5E4A)))),
              Text(badge, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF9C7B37))),
            ]),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      );

  Widget _weekBars() {
    const days = ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج'];
    final top = max(1, weekWirds.reduce(max));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(children: [
                if (weekWirds[i] > 0) Text('${weekWirds[i]}', style: const TextStyle(fontSize: 10, color: Color(0xFF5F7069))),
                Container(
                  height: max(8.0, 68 * weekWirds[i] / top),
                  decoration: BoxDecoration(
                    color: weekWirds[i] > 0 ? const Color(0xFF1B5E4A) : const Color(0xFFF7F1E3),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                  ),
                ),
                const SizedBox(height: 4),
                Text(days[i], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF5F7069))),
              ]),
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
