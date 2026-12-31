import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/wird_plan.dart';
import 'error_reporter.dart';

/// موعد إشعار. نصه في assets/messages.json (نفس الملف للتطبيق والموقع والسيرفر).
class Reminder {
  final DateTime at;
  final String kind; // remind = الورد اليومي، away = غاب فترة، quiz = اختبار مفاجئ
  final int index;
  const Reminder(this.at, this.kind, this.index);

  @override
  String toString() => '${at.millisecondsSinceEpoch}:$kind:$index';
}

/// مواعيد الاختبار في يوم رقمه [day]، بالدقائق من أول اليوم. من غير ساعة مختارة: بين ١٠ الصبح و ٨ بالليل، في وقت مختلف كل يوم.
List<int> _quizMinutes(WirdPlan plan, int day) {
  final every = switch (plan.quizFreq) { 'twice' || 'daily' => 1, 'every2' => 2, 'weekly' => 7, _ => 0 };
  if (every == 0 || day % every != 0) return const [];
  final twice = plan.quizFreq == 'twice';
  final first = plan.quizHour >= 0 ? plan.quizHour * 60 : 600 + day * 7919 % (twice ? 240 : 600);
  final second = plan.quizHour2 >= 0 ? plan.quizHour2 * 60 : 960 + day * 5381 % 240;
  return [first, if (twice && second != first) second];
}

/// فات ميعاد اختبار ولم يظهر بعد؟ [seen]: آخر مرة ظهر فيها اختبار (المقابل: quizDue في index.html).
bool quizDue(DateTime now, WirdPlan plan, DateTime? seen) {
  if (plan.memorizedGlobalAyahs.isEmpty) return false;
  final after = seen ?? DateTime(now.year, now.month, now.day);
  final today = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ 86400000;
  for (var d = 0; d <= 7; d++) {
    for (final m in _quizMinutes(plan, today - d)) {
      final at = DateTime(now.year, now.month, now.day - d, m ~/ 60, m % 60);
      if (!at.isAfter(now) && at.isAfter(after)) return true;
    }
  }
  return false;
}

/// كل الإشعارات القادمة لو المستخدم لم يفتح التطبيق من الآن. تُحسب من جديد مع كل فتح.
/// المقابل: planReminders في index.html — أي تعديل هنا يلزم تكراره هناك.
List<Reminder> planReminders(DateTime now, WirdPlan plan) {
  DateTime at(int day, int minutes) => DateTime(now.year, now.month, now.day + day, minutes ~/ 60, minutes % 60);
  // رقم اليوم نفسه يحدد الموعد: فتح التطبيق أكثر من مرة لا يغيّر مواعيد الاختبار.
  final today = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ 86400000;
  final out = <Reminder>[];

  if (plan.remindHour >= 0) {
    final recitedToday = plan.lastWirdDate == WirdPlan.dayKey(now);
    for (final d in const [0, 1, 2, 3, 5, 7, 10, 14, 21, 30, 45, 60]) {
      if (d == 0 && recitedToday) continue;
      out.add(Reminder(at(d, plan.remindHour * 60), d < 3 ? 'remind' : 'away', (today + d) % 5));
    }
  }
  if (plan.memorizedGlobalAyahs.isNotEmpty) {
    for (var d = 0; d <= (plan.quizFreq == 'twice' || plan.quizFreq == 'daily' ? 7 : 21); d++) {
      final times = _quizMinutes(plan, today + d);
      for (var i = 0; i < times.length; i++) {
        out.add(Reminder(at(d, times[i]), 'quiz', (today + d + i) % 3));
      }
    }
  }
  return out.where((r) => r.at.isAfter(now)).toList()..sort((a, b) => a.at.compareTo(b.at));
}

/// يسلّم المواعيد لأندرويد (Reminders.kt)، وهو الذي يعرضها والتطبيق مغلق.
class ReminderService {
  ReminderService._();
  static final instance = ReminderService._();
  static const _channel = MethodChannel('sanad/reminders');

  Map<String, dynamic>? _messages;

  Future<Map<String, dynamic>> _entry(Reminder r) async {
    final all = _messages ??= jsonDecode(await rootBundle.loadString('assets/messages.json')) as Map<String, dynamic>;
    final list = all[r.kind] as List, m = list[r.index % list.length] as Map;
    return {
      'at': r.at.millisecondsSinceEpoch,
      'title': m['title'],
      'body': m['quote'] == null ? m['body'] : '﴿${m['quote']}﴾ [${m['ref']}]\n${m['body']}',
      'uri': r.kind == 'quiz' ? 'sanad://quiz' : 'sanad://recite',
    };
  }

  Future<void> update(WirdPlan plan) async {
    try {
      final list = [for (final r in planReminders(DateTime.now(), plan)) await _entry(r)];
      await _channel.invokeMethod('set', jsonEncode(list));
    } on MissingPluginException {
      // منصة بلا إشعارات محلية
    } catch (e) {
      reportError('reminders not set', e);
    }
  }

  /// هل الموبايل يسمح لسند بالإشعارات؟
  Future<bool> allowed() async {
    try {
      return await _channel.invokeMethod<bool>('allowed') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// توفير البطارية شغّال على سند؟ وقتها بعض الموبايلات توقف الإشعارات بعد قفل التطبيق.
  Future<bool> batteryLimited() async {
    try {
      return await _channel.invokeMethod<bool>('batteryLimited') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openAppInfo() => _channel.invokeMethod('openAppInfo');

  Future<void> openSettings() => _channel.invokeMethod('openSettings');

  Future<void> test() async {
    final now = DateTime.now();
    await _channel.invokeMethod('show', jsonEncode(await _entry(Reminder(now, 'remind', now.second))));
  }
}
