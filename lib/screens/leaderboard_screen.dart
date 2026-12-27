import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/error_reporter.dart';
import '../services/leaderboard_service.dart';

class LeaderboardScreen extends StatefulWidget {
  final String uid; // '' = زائر
  final String username;
  final String refCode;
  final int myMonthlyPoints;
  final Future<void> Function(String) onUpdateUsername;
  final VoidCallback onSignIn;

  const LeaderboardScreen({
    super.key,
    required this.uid,
    required this.username,
    required this.refCode,
    required this.myMonthlyPoints,
    required this.onUpdateUsername,
    required this.onSignIn,
  });

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  List<LeaderboardEntry> _top20 = const [];
  LeaderboardEntry? _me;
  int? _myRank;
  bool _loading = false;
  bool _failed = false;
  int _seq = 0;
  late final TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.username);
    _load();
  }

  @override
  void didUpdateWidget(LeaderboardScreen old) {
    super.didUpdateWidget(old);
    if (old.username != widget.username) _nameCtrl.text = widget.username;
    if (old.uid != widget.uid || old.myMonthlyPoints != widget.myMonthlyPoints || old.username != widget.username) _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    if (widget.uid.isEmpty) return;
    _loading = true;
    _failed = false;
    try {
      final r = await LeaderboardService.instance.load(widget.uid, cacheKey: '${widget.myMonthlyPoints}|${widget.username}');
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        _top20 = r.top;
        _me = r.me;
        _myRank = r.myRank;
      });
    } catch (e) {
      reportError('leaderboard failed', e);
      if (mounted && seq == _seq) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _saveName() async {
    final name = _nameCtrl.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (name.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.onUpdateUsername(name);
      messenger.showSnackBar(const SnackBar(content: Text('تم حفظ اسمك في الترتيب')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر حفظ الاسم، اتأكد من الإنترنت')));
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
    final signedIn = widget.uid.isNotEmpty;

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
                  _RuleChip(text: 'اختبار مفاجئ من غير تلميح: +٣'),
                  _RuleChip(text: 'صديق يسجّل من رابطك: +١٠'),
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
                        SnackBar(content: Text(signedIn ? 'تم نسخ رابط الدعوة الخاص بك' : 'تم النسخ. سجّل دخولك الأول عشان النقط تتحسب لك')),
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
        if (signedIn) Container(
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
                  maxLength: 40,
                  decoration: const InputDecoration(
                    labelText: 'اسمك في الترتيب (يظهر لكل المستخدمين)',
                    counterText: '',
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B5E4A)),
                onPressed: _saveName,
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
        if (!signedIn) ...[
          const Text(
            'سجّل دخولك عشان تدخل الترتيب وتشوف مكانك.',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF5F7069)),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: widget.onSignIn, child: const Text('تسجيل الدخول')),
        ] else if (_failed) ...[
          const Text('تعذّر تحميل الترتيب. اتأكد من الإنترنت.'),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => setState(() { _load(); }), child: const Text('إعادة المحاولة')),
        ] else if (_loading && _top20.isEmpty)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
        else ...[
          for (final (i, e) in _top20.indexed)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: e.uid == widget.uid ? const Color(0xFFE8F2EE) : i == 0 ? const Color(0xFFF7F1E3) : Colors.white,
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
                      // المتساوون في النقاط لهم نفس الترتيب
                      '${_top20.indexWhere((x) => x.monthlyPoints == e.monthlyPoints) + 1}',
                      style: TextStyle(
                        color: i == 0 ? Colors.white : const Color(0xFF1B5E4A),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      e.uid == widget.uid ? '${e.username} (أنت)' : e.username,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                  Text(
                    '${e.monthlyPoints} نقطة',
                    style: const TextStyle(color: Color(0xFF1B5E4A), fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ],
              ),
            ),
          if (_myRank != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F1E3),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFC5A059)),
              ),
              child: Text(
                'ترتيبك: $_myRank · ${_me!.monthlyPoints} نقطة',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1B5E4A)),
              ),
            ),
        ],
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
