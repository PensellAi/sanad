import 'package:flutter/material.dart';
import '../services/error_reporter.dart';
import '../services/leaderboard_service.dart';
import '../services/moderation_service.dart';
import '../services/quran_api_service.dart';

const _green = Color(0xFF1B5E4A), _muted = Color(0xFF5F7069);
String _ar(int n) => QuranApiService.arDigits(n);

/// تظهر لصاحب التطبيق فقط: عدد المستخدمين وقائمتهم، وبلاغات الأسماء.
class OwnerCard extends StatefulWidget {
  const OwnerCard({super.key});

  @override
  State<OwnerCard> createState() => _OwnerCardState();
}

class _OwnerCardState extends State<OwnerCard> {
  final _service = ModerationService.instance;
  int? _users;
  List<NameReport>? _reports;
  Map<String, String> _hidden = const {};
  bool _failed = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final (users, reports, hidden) = await (_service.countUsers(), _service.reports(), _service.hiddenNames()).wait;
      if (!mounted) return;
      setState(() {
        _users = users;
        _reports = reports;
        _hidden = hidden;
        _failed = false;
      });
    } catch (e) {
      reportError('owner card', e);
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _do(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      LeaderboardService.instance.forget(); // الترتيب يظهر بعد التعديل فوراً
      messenger.showSnackBar(SnackBar(content: Text(done)));
      await _load();
    } catch (e) {
      reportError('moderation', e);
      messenger.showSnackBar(const SnackBar(content: Text('ما اتنفذش. اتأكد من النت وجرّب تاني')));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    const title = TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _green);
    final reports = _reports;
    return Card(
      color: const Color(0xFFF7F1E3),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_failed) ...[
            const Text('بيانات المستخدمين والبلاغات ما ظهرتش. اتأكد من النت، وإن قواعد Firebase الجديدة اتنشرت.'),
            TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
          ] else ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.people_alt_outlined, color: _green),
              title: Text('المستخدمين المسجّلين: ${_users == null ? '…' : _ar(_users!)}', style: title),
              subtitle: const Text('اضغط عشان تشوفهم كلهم', style: TextStyle(fontSize: 12)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _users == null ? null : () => Navigator.push(
                  context, MaterialPageRoute<void>(builder: (_) => UsersScreen(total: _users!))),
            ),
            const Divider(),
            Text('بلاغات الأسماء${reports == null || reports.isEmpty ? '' : ' (${_ar(reports.length)})'}', style: title),
            if (reports != null && reports.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 6), child: Text('مفيش بلاغات.', style: TextStyle(fontSize: 13))),
            for (final r in reports ?? const <NameReport>[]) ...[
              const SizedBox(height: 10),
              Text('«${r.name}»', style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('عدد البلاغات: ${_ar(r.ids.length)}', style: const TextStyle(fontSize: 12, color: _muted)),
              Row(children: [
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)),
                  onPressed: _busy ? null : () => _do(() => _service.resolve(r, hide: true), 'الاسم اختفى من الترتيب عند الكل'),
                  child: const Text('أخفي الاسم'),
                )),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(
                  onPressed: _busy ? null : () => _do(() => _service.resolve(r, hide: false), 'اتجاهلنا البلاغ'),
                  child: const Text('تجاهل'),
                )),
              ]),
            ],
            if (_hidden.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text('أسماء أخفيتها', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _muted)),
              for (final e in _hidden.entries)
                Row(children: [
                  Expanded(child: Text(e.value, overflow: TextOverflow.ellipsis)),
                  TextButton(
                    onPressed: _busy ? null : () => _do(() => _service.restore(e.key), 'الاسم رجع يظهر'),
                    child: const Text('رجّعه'),
                  ),
                ]),
            ],
          ],
        ]),
      ),
    );
  }
}

/// كل المسجّلين، آخر من استخدم سند أولاً.
class UsersScreen extends StatefulWidget {
  final int total;
  const UsersScreen({super.key, required this.total});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _users = <AppUser>[];
  String _after = '', _search = '';
  bool _loading = true, _failed = false, _more = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await ModerationService.instance.users(_after);
      if (!mounted) return;
      _more = page.length == ModerationService.pageSize;
      if (page.isNotEmpty) _after = page.last.uid;
      _users.addAll(page);
      final never = DateTime(2000);
      _users.sort((a, b) => (b.lastSeen ?? never).compareTo(a.lastSeen ?? never));
    } catch (e) {
      reportError('users list', e);
      _failed = true;
    }
    if (mounted) setState(() => _loading = false);
  }

  static String _date(DateTime? d) => d == null ? '' : ' · آخر نشاط ${_ar(d.day)}/${_ar(d.month)}/${_ar(d.year)}';

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final shown = [for (final u in _users) if (q.isEmpty || u.name.toLowerCase().contains(q) || u.email.toLowerCase().contains(q)) u];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text('المستخدمين (${_ar(widget.total)})')),
        body: SafeArea(child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: const InputDecoration(labelText: 'دوّر بالاسم أو الإيميل', prefixIcon: Icon(Icons.search), isDense: true),
            ),
          ),
          Expanded(child: ListView.builder(
            itemCount: shown.length + 1,
            itemBuilder: (_, i) {
              if (i == shown.length) {
                return Padding(padding: const EdgeInsets.all(16), child: Center(
                  child: _loading
                      ? const CircularProgressIndicator()
                      : _failed
                          ? TextButton(onPressed: _load, child: const Text('ما حمّلش. إعادة المحاولة'))
                          : _more
                              ? OutlinedButton(onPressed: _load, child: const Text('حمّل كمان'))
                              : Text(shown.isEmpty ? 'مفيش حد بالاسم ده' : 'دول كلهم', style: const TextStyle(color: _muted)),
                ));
              }
              final u = shown[i];
              return ListTile(
                leading: CircleAvatar(
                    backgroundColor: const Color(0xFFE8F2EE),
                    child: Text(_ar(i + 1), style: const TextStyle(color: _green, fontSize: 12, fontWeight: FontWeight.w800))),
                title: Text(u.name.isEmpty ? 'لسه ما كتبش اسم' : u.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${u.email}\nحافظ ${_ar(u.ayahs)} آية${_date(u.lastSeen)}', style: const TextStyle(fontSize: 12)),
                isThreeLine: true,
              );
            },
          )),
        ])),
      ),
    );
  }
}
