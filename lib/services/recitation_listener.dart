import 'dart:async';
import 'dart:io';
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'error_reporter.dart';
import 'mic_permission.dart';

/// يبقي المايك شغالاً طول التسميع.
///
/// التعرف الصوتي في أندرويد جلسات قصيرة: كل جلسة تنتهي بعد جملة أو سكوت أو خطأ، وأحياناً بدون
/// أي إشعار. هنا كل نهاية تفتح جلسة جديدة، وجلسة واحدة فقط تعمل في أي وقت.
class RecitationListener {
  RecitationListener({
    required this.onSession,
    required this.onHeard,
    required this.onStopped,
    required this.onOffline,
    SpeechToText? speech,
    Future<bool> Function()? online,
  })  : _speech = speech ?? SpeechToText(),
        _online = online ?? (() => (testOnline ?? _reachable)());

  /// بدأت جلسة جديدة: النص يبدأ من الصفر.
  final VoidCallback onSession;

  /// كل الصيغ المحتملة لما قيل في الجلسة الحالية، الأرجح أولاً.
  final ValueChanged<List<String>> onHeard;

  /// توقف نهائي لسبب لا يصلحه إعادة المحاولة.
  final ValueChanged<String> onStopped;

  /// true: النت فاصل ومش قادرين نسمع. المايك يفضل مفتوح، ويكمّل وحده لما النت يرجع (false).
  final ValueChanged<bool> onOffline;
  final Future<bool> Function() _online;

  @visibleForTesting
  static Future<bool> Function()? testOnline;

  static Future<bool> _reachable() async {
    try {
      (await Socket.connect('www.google.com', 443, timeout: const Duration(seconds: 3))).destroy(); // التعرف الصوتي نفسه من جوجل
      return true;
    } catch (_) {
      return false;
    }
  }

  static const _silence = Duration(seconds: 8);
  static const _stuckAfter = Duration(seconds: 12);
  static const _maxFailures = 8;

  final SpeechToText _speech;
  bool _want = false;
  bool _onDevice = false; // الإنترنت مقطوع: نجرب التعرف الصوتي الموجود على الموبايل نفسه
  bool _waiting = false; // ولا يوجد تعرف صوتي عربي على الموبايل: ننتظر النت
  bool _heardOnDevice = false;
  bool _heardNow = false; // سمعنا شيئاً في الجلسة الحالية
  bool _told = false;
  bool _checking = false;
  int _netFailures = 0;
  Timer? _netCheck;
  bool _opening = false;
  int _session = 0;
  int _failures = 0;
  DateTime _openedAt = DateTime(2000);
  DateTime _lastEvent = DateTime(2000);
  Timer? _reopen;
  Timer? _watchdog;

  bool get isActive => _want;

  /// يرجع false لو المايك غير متاح أو بدون صلاحية.
  Future<bool> start() async {
    if (_want) return true;
    _want = true;
    var ok = false;
    try {
      ok = await _speech.initialize();
    } catch (e) {
      reportError('mic', e); // موبايل من غير خدمة تعرف صوتي
    }
    if (!ok) _want = false;
    if (!_want) return ok;
    unawaited(MicPermission.keepAwake(true));
    // إضافة المايك تتجاهل المستمعين في كل initialize بعد الأول، فتظل مربوطة بشاشة مغلقة.
    _speech.statusListener = _onStatus;
    _speech.errorListener = (e) => _onError(e.errorMsg);
    _failures = 0;
    _onDevice = _waiting = _heardOnDevice = false;
    _netFailures = 0;
    _watchdog?.cancel();
    _watchdog = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!_opening && !_waiting && _reopen?.isActive != true && clock.now().difference(_lastEvent) > _stuckAfter) _open();
    });
    await _open();
    return true;
  }

  Future<void> stop() async {
    if (_want) unawaited(MicPermission.keepAwake(false));
    _want = false;
    _session++;
    _reopen?.cancel();
    _watchdog?.cancel();
    _netCheck?.cancel();
    _told = false;
    try {
      await _speech.cancel();
    } catch (_) {}
  }

  void _tell(bool offline) {
    if (_told != offline) onOffline(_told = offline);
  }

  /// النت فاصل: نجرب التعرف الموجود على الموبايل، ونرجع للنت أول ما يرجع.
  void _goOffline() {
    _onDevice = true;
    _netCheck?.cancel();
    _netCheck = Timer.periodic(const Duration(seconds: 3), (timer) async {
      if (_checking) return;
      _checking = true;
      final back = await _online();
      _checking = false;
      if (!back || !_want || timer != _netCheck) return;
      timer.cancel();
      _onDevice = _waiting = false;
      _netFailures = _failures = 0;
      _tell(false);
      _schedule(Duration.zero);
    });
    _schedule(const Duration(milliseconds: 100));
  }

  /// [failed]: التعرف الصوتي قال إن النت فاصل. وإلا جلسة انتهت من غير ما نسمع شيئاً.
  Future<void> _checkNet({required bool failed}) async {
    final session = _session;
    if (_checking) {
      if (failed) _schedule(const Duration(seconds: 1));
      return;
    }
    _checking = true;
    final online = await _online();
    _checking = false;
    if (!_want || _onDevice || (!failed && session != _session && _heardNow)) return;
    if (!online) return _goOffline();
    if (!failed) return;
    if (++_netFailures >= 2) _tell(true); // متصل لكن النت ضعيف: نفضل نحاول
    _schedule(Duration(seconds: _netFailures.clamp(1, 5)));
  }

  void _schedule(Duration delay) {
    if (!_want) return;
    _reopen?.cancel();
    _reopen = Timer(delay, _open);
  }

  Future<void> _open() async {
    if (!_want || _opening || _waiting) return;
    _opening = true;
    _reopen?.cancel();
    final session = ++_session;
    try {
      await _speech.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      if (!_want || session != _session) return;
      _openedAt = _lastEvent = clock.now();
      _heardNow = false;
      onSession();
      await _speech.listen(
        onResult: (result) => _onResult(session, result),
        listenOptions: SpeechListenOptions(
          localeId: 'ar-EG',
          listenMode: ListenMode.dictation,
          onDevice: _onDevice,
          // إضافة المايك لا تنتبه لتغيّر onDevice إلا لو تغيّر معه إعداد آخر
          pauseFor: _onDevice ? _silence + const Duration(seconds: 1) : _silence,
        ),
      );
    } catch (e) {
      reportError('listen failed', e);
      _opening = false;
      _fail(const Duration(milliseconds: 400));
    } finally {
      _opening = false;
    }
    // أوقف المستخدم المايك أثناء الفتح
    if (!_want) {
      try {
        await _speech.cancel();
      } catch (_) {}
    }
  }

  void _onResult(int session, SpeechRecognitionResult result) {
    if (!_want || session != _session) return;
    _lastEvent = clock.now();
    _failures = _netFailures = 0;
    _heardNow = true;
    if (_onDevice) _heardOnDevice = true;
    _tell(false);
    onHeard([for (final a in result.alternates) a.recognizedWords]);
    // لا ننتظر إشعار الانتهاء: قد يتأخر عدة ثوانٍ يكون المايك فيها مغلقاً
    if (result.finalResult && _want) _schedule(Duration.zero);
  }

  void _onStatus(String status) {
    if (!_want || _opening) return;
    _lastEvent = clock.now();
    if (_waiting) return;
    if (status != SpeechToText.listeningStatus && _reopen?.isActive != true) {
      _schedule(const Duration(milliseconds: 50));
    }
  }

  void _onError(String error) {
    if (!_want || _opening || _waiting) return;
    if (error.startsWith('error_network') || (_onDevice && error != 'error_no_match' && error != 'error_speech_timeout' && error != 'error_permission' && error != 'error_busy')) {
      _reopen?.cancel();
      if (!_onDevice) {
        unawaited(_checkNet(failed: true));
        return;
      }
      _waiting = true;
      return _tell(true);
    }
    switch (error) {
      case 'error_permission':
        _giveUp('اسمح للتطبيق باستخدام المايك من إعدادات الموبايل');
      case 'error_language_not_supported' || 'error_language_unavailable':
        _giveUp('التعرف على اللغة العربية غير متاح على الجهاز. حدّث تطبيق Google وجرّب تاني');
      case 'error_no_match' || 'error_speech_timeout':
        if (_onDevice && !_heardOnDevice) _tell(true); // الموبايل مش بيفهم عربي من غير نت
        if (!_onDevice) {
          _tell(false); // السيرفر رد
          if (!_heardNow) unawaited(_checkNet(failed: false)); // موبايلات لا تبلّغ أن النت فاصل
        }
        _schedule(const Duration(milliseconds: 50)); // سكوت عادي
      default:
        _fail(Duration(milliseconds: 400 * (_failures + 1)));
    }
  }

  void _fail(Duration delay) {
    if (!_want) return;
    // جلسة عاشت فترة ثم انقطعت ليست عطلاً متكرراً
    if (clock.now().difference(_openedAt) > const Duration(seconds: 3)) _failures = 0;
    if (++_failures >= _maxFailures) {
      _giveUp('المايك مشغول. اقفل أي تطبيق بيستخدمه وجرّب تاني');
    } else {
      _schedule(delay);
    }
  }

  void _giveUp(String message) {
    stop();
    onStopped(message);
  }
}
