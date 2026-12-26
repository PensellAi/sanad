import 'package:flutter/material.dart';
import '../services/cloud_service.dart';
import '../services/error_reporter.dart';

/// تظهر لصاحب التطبيق فقط (firestore.rules ترفض غيره): إشعار لكل المسجّلين.
class BroadcastCard extends StatefulWidget {
  const BroadcastCard({super.key});

  @override
  State<BroadcastCard> createState() => _BroadcastCardState();
}

class _BroadcastCardState extends State<BroadcastCard> {
  final _title = TextEditingController(), _body = TextEditingController();
  bool _sending = false;
  String _last = '';

  @override
  void initState() {
    super.initState();
    _loadLast();
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _loadLast() async {
    try {
      final m = await CloudService.instance.lastBroadcast();
      if (m == null || !mounted) return;
      setState(() => _last = 'آخر رسالة: «${m['title']}» — ${m['result'] ?? (m['sent'] == true ? 'بتتبعت دلوقتي' : 'مستنية دورها')}');
    } catch (e) {
      reportError('last broadcast', e);
    }
  }

  Future<void> _send() async {
    final title = _title.text.trim(), body = _body.text.trim();
    void toast(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    if (title.isEmpty || body.isEmpty) return toast('اكتب العنوان والرسالة');
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('نبعتها لكل المسجّلين؟'),
        content: Text('$title\n\n$body'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('لأ، استنى')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ابعت')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _sending = true);
    try {
      await CloudService.instance.sendBroadcast(title, body);
      if (!mounted) return;
      _title.clear();
      _body.clear();
      toast('تمام، هتوصل للناس خلال نص ساعة تقريباً');
      await _loadLast();
    } catch (e) {
      reportError('broadcast', e);
      if (mounted) toast('ما اتبعتتش. اتأكد من النت، وإن قواعد Firebase الجديدة اتنشرت');
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFF7F1E3),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('ابعت إشعار لكل المسجّلين', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1B5E4A))),
            TextField(controller: _title, maxLength: 60, decoration: const InputDecoration(labelText: 'العنوان')),
            TextField(controller: _body, maxLength: 300, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'الرسالة')),
            FilledButton(onPressed: _sending ? null : _send, child: Text(_sending ? 'بنبعت…' : 'ابعت')),
            if (_last.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_last, style: const TextStyle(fontSize: 12))),
          ],
        ),
      ),
    );
  }
}
