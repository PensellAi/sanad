import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/leaderboard_service.dart';

class LeaderboardScreen extends StatefulWidget {
  final String username;
  final String refCode;
  final int myMonthlyPoints;
  final int myCompletedWirds;
  final int myVerifiedReferrals;
  final ValueChanged<String> onUpdateUsername;

  const LeaderboardScreen({
    super.key,
    required this.username,
    required this.refCode,
    required this.myMonthlyPoints,
    required this.myCompletedWirds,
    required this.myVerifiedReferrals,
    required this.onUpdateUsername,
  });

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  List<LeaderboardEntry> _top20 = const [];
  bool _loading = true;
  late TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.username);
    _load();
  }

  Future<void> _load() async {
    final list = await LeaderboardService.instance.fetchTop20();
    if (mounted) {
      setState(() {
        _top20 = list;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inviteLink = LeaderboardService.buildInviteLink(widget.refCode);
    final entries = _top20;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // بطاقة النقاط والدعوة
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF1B5E4A),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'ترتيب المستخدمين خلال الشهر',
                style: TextStyle(color: Color(0xFFF7F1E3), fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'كل ما تستخدم سند أكتر وتتقدم في الحفظ ترتيبك بيعلى بين أول ٢٠ مستخدم:',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 12),
              const Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _RuleChip(text: 'فتح يومي: +١ نقطة'),
                  _RuleChip(text: 'حفظ ورد: +١ نقطة'),
                  _RuleChip(text: 'دعوة صديق يدخل عبر رابطك: +١٠ نقاط'),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'نقاطك هذا الشهر: ${widget.myMonthlyPoints}',
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: inviteLink));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ رابط الدعوة الخاص بك')),
                      );
                    },
                    icon: const Icon(Icons.share, size: 16),
                    label: const Text('نسخ رابط الدعوة'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // اختيار / تعديل اسم المستخدم (اليوزر نيم)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0x44C5A059)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم المستخدم في الترتيب',
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B5E4A)),
                onPressed: () {
                  final v = _nameCtrl.text.trim();
                  if (v.isNotEmpty) widget.onUpdateUsername(v);
                },
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'أعلى ٢٠ مستخدم هذا الشهر',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF1B5E4A)),
        ),
        const SizedBox(height: 8),
        if (_loading)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
        else if (entries.isEmpty)
          // بدون تسجيل دخول داخل التطبيق لا يمكن قراءة الترتيب، ولا نعرض مركزاً وهمياً.
          const Text(
            'الترتيب العام متاح حالياً في نسخة الويب بعد تسجيل الدخول. نقاطك هنا محفوظة على جهازك وبتفتحلك أشكال الودجت.',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF5F7069)),
          )
        else
          for (int i = 0; i < entries.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: i == 0 ? const Color(0xFFF7F1E3) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: i < 3 ? const Color(0xFFC5A059) : const Color(0x22C5A059),
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: i == 0 ? const Color(0xFFC5A059) : const Color(0xFFE8F2EE),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        color: i == 0 ? Colors.white : const Color(0xFF1B5E4A),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      entries[i].username,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                  Text(
                    '${entries[i].monthlyPoints} نقطة',
                    style: const TextStyle(color: Color(0xFF1B5E4A), fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _RuleChip extends StatelessWidget {
  final String text;
  const _RuleChip({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white12,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: const Color(0x66C5A059)),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}
