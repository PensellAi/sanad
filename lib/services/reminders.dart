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
    final every = switch (plan.quizFreq) { 'twice' || 'daily' => 1, 'every2' => 2, 'weekly' => 7, _ => 0 };
    for (var d = 0; every > 0 && d <= (every == 1 ? 7 : 21); d++) {
      final day = today + d;
      if (day % every != 0) continue;
      // بين ١٠ الصبح و ٨ بالليل، في وقت مختلف كل يوم
      if (plan.quizFreq == 'twice') {
        out.add(Reminder(at(d, 600 + day * 7919 % 240), 'quiz', day % 3));
        out.add(Reminder(at(d, 960 + day * 5381 % 240), 'quiz', (day + 1) % 3));
      } else {
        out.add(Reminder(at(d, 600 + day * 7919 % 600), 'quiz', day % 3));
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

  Future<void> openSettings() => _channel.invokeMethod('openSettings');

  Future<void> test() async {
    final now = DateTime.now();
    await _channel.invokeMethod('show', jsonEncode(await _entry(Reminder(now, 'remind', now.second))));
  }
}
