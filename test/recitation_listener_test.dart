import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/services/recitation_listener.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// يقلّد إضافة المايك: مثيل واحد مشترك، وinitialize الثانية لا تغيّر المستمعين.
class _FakeSpeech implements SpeechToText {
  @override
  SpeechStatusListener? statusListener;
  @override
  SpeechErrorListener? errorListener;
  SpeechResultListener? onResult;
  bool? onDevice;
  int listens = 0, open = 0, maxOpen = 0;

  @override
  Future<bool> initialize({onError, onStatus, debugLogging = false, finalTimeout = Duration.zero, options}) async => true;
  @override
  Future<void> cancel() async {
    if (open > 0) {
      open--;
      statusListener?.call('notListening');
    }
  }

  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName != #listen) return super.noSuchMethod(i);
    listens++;
    open++;
    if (open > maxOpen) maxOpen = open;
    onDevice = (i.namedArguments[#listenOptions] as SpeechListenOptions).onDevice;
    onResult = i.namedArguments[#onResult] as SpeechResultListener?;
    statusListener?.call('listening');
    return Future<void>.value();
  }

  void say(String text, {bool last = false}) =>
      onResult!(SpeechRecognitionResult([SpeechRecognitionWords(text, null, 1)], last ? 2 : 0));
  void end() {
    open = 0;
    statusListener!('notListening');
    statusListener!('done');
  }

  void fail(String e) {
    end();
    errorListener!(SpeechRecognitionError(e, true));
  }
}

void main() {
  void run(void Function(FakeAsync, _FakeSpeech, RecitationListener, List<String> heard, List<String> stopped) body) =>
      fakeAsync((t) {
        final speech = _FakeSpeech(), heard = <String>[], stopped = <String>[];
        final mic = RecitationListener(onSession: () {}, onHeard: (a) => heard.add(a.first), onStopped: stopped.add, onOffline: (_) {}, speech: speech, online: () async => true);
        mic.start();
        t.elapse(const Duration(milliseconds: 100));
        body(t, speech, mic, heard, stopped);
        mic.stop();
      });

  test('يكمل فوراً بعد كل جملة، وجلسة واحدة فقط في كل وقت', () => run((t, s, mic, heard, stopped) {
        for (var i = 0; i < 20; i++) {
          s.say('كلمة $i', last: true);
          s.end(); // الإشعار المتأخر لا يفتح جلسة ثانية
          t.elapse(const Duration(milliseconds: 150));
        }
        expect((s.listens, s.maxOpen, heard.length), (21, 1, 20));
      }));

  test('السكوت والأخطاء العابرة لا توقف المايك', () => run((t, s, mic, heard, stopped) {
        for (var i = 0; i < 30; i++) {
          s.fail(i.isEven ? 'error_no_match' : 'error_speech_timeout');
          t.elapse(const Duration(seconds: 1));
        }
        s.fail('error_busy');
        t.elapse(const Duration(seconds: 1));
        expect([s.open, stopped], [1, <String>[]]);
      }));

  test('لو المايك علّق بدون إشعار يفتح من جديد', () => run((t, s, mic, heard, stopped) {
        final before = s.listens;
        t.elapse(const Duration(seconds: 20));
        expect(s.listens, greaterThan(before));
      }));

  test('شاشة تسميع جديدة تستلم المايك من القديمة', () => run((t, s, mic, heard, stopped) {
        mic.stop();
        final heard2 = <String>[];
        final mic2 = RecitationListener(onSession: () {}, onHeard: (a) => heard2.add(a.first), onStopped: (_) {}, onOffline: (_) {}, speech: s, online: () async => true);
        mic2.start();
        t.elapse(const Duration(milliseconds: 100));
        s.say('أ', last: true);
        t.elapse(const Duration(milliseconds: 100));
        s.end();
        t.elapse(const Duration(milliseconds: 200));
        s.say('ب');
        expect([heard, heard2, s.open], [<String>[], ['أ', 'ب'], 1]);
        mic2.stop();
      }));

  test('بعد الإيقاف لا يفتح وحده، وانقطاع النت المستمر يظهر رسالة', () {
    run((t, s, mic, heard, stopped) {
      mic.stop();
      final n = s.listens;
      t.elapse(const Duration(minutes: 1));
      expect(s.listens, n);
    });
  });

  group('النت فاصل', () {
    var online = true;
    void net(void Function(FakeAsync, _FakeSpeech, RecitationListener, List<bool> told, List<String> stopped) body) => fakeAsync((t) {
          final speech = _FakeSpeech(), told = <bool>[], stopped = <String>[];
          final mic = RecitationListener(onSession: () {}, onHeard: (_) {}, onStopped: stopped.add, onOffline: told.add, speech: speech, online: () async => online);
          mic.start();
          t.elapse(const Duration(milliseconds: 100));
          body(t, speech, mic, told, stopped);
          expect(speech.maxOpen, 1);
          mic.stop();
          final n = speech.listens;
          t.elapse(const Duration(minutes: 1));
          expect(speech.listens, n, reason: 'بعد الإيقاف لا يعيد نفسه');
        });
    void wait(FakeAsync t) => t.elapse(const Duration(milliseconds: 300));

    test('الموبايل يفهم عربي من غير نت: يكمّل من غير رسالة، ويرجع للنت وحده', () {
      online = false;
      net((t, s, mic, told, stopped) {
        s.fail('error_network');
        wait(t);
        expect(s.onDevice, true);
        s.say('سمعت');
        s.fail('error_no_match');
        wait(t);
        expect([told, stopped, mic.isActive], [<bool>[], <String>[], true]);
        online = true;
        t.elapse(const Duration(seconds: 4));
        expect(s.onDevice, false);
      });
    });
    for (final error in ['error_language_unavailable', 'error_network', 'error_no_match']) {
      test('الموبايل مش بيفهم عربي من غير نت ($error): رسالة، ولما النت يرجع يسمع على طول', () {
        online = false;
        net((t, s, mic, told, stopped) {
          s.fail('error_network');
          wait(t);
          s.fail(error);
          wait(t);
          expect([told, stopped, mic.isActive], [[true], <String>[], true]);
          t.elapse(const Duration(minutes: 2));
          expect(told, [true]);
          online = true;
          t.elapse(const Duration(seconds: 4));
          expect([told, s.onDevice, s.open], [[true, false], false, 1]);
          s.say('سمعت');
          expect(told, [true, false]);
        });
      });
    }
    test('موبايل لا يبلّغ أن النت فاصل، بيسكت بس', () {
      online = false;
      net((t, s, mic, told, stopped) {
        s.fail('error_speech_timeout');
        wait(t);
        expect(s.onDevice, true);
        s.fail('error_speech_timeout');
        wait(t);
        expect(told, [true]);
      });
    });
    test('النت شغال وضعيف: يفضل يحاول، والرسالة تختفي لما يسمع', () {
      online = true;
      net((t, s, mic, told, stopped) {
        for (var i = 0; i < 12; i++) {
          s.fail('error_network');
          t.elapse(const Duration(seconds: 6));
        }
        expect([told, stopped, mic.isActive, s.onDevice], [[true], <String>[], true, false]);
        s.say('سمعت');
        expect(told, [true, false]);
      });
    });
    test('سكوت عادي والنت شغال: ولا رسالة', () {
      online = true;
      net((t, s, mic, told, stopped) {
        for (var i = 0; i < 10; i++) {
          s.fail('error_no_match');
          wait(t);
        }
        expect([told, s.onDevice], [<bool>[], false]);
      });
    });
  });
}
