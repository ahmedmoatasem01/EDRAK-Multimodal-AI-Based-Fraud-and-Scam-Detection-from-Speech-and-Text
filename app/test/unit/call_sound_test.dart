import 'dart:async';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/current_call.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/platform/call_audio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../hand_backend.dart';

/// Task 7.3: when the store opens the microphone of a call, and when it closes it.
void main() {
  late _Calls backend;
  late _Audio audio;
  late Store store;

  void check(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        backend = _Calls();
        audio = _Audio();
        final container = ProviderContainer(
          overrides: [
            backendProvider.overrideWithValue(backend),
            callAudioProvider.overrideWithValue(audio),
          ],
        );
        store = container.read(storeProvider.notifier);
        await body(tester);
        container.dispose();
        await tester.pump(const Duration(minutes: 1));
        expect(audio.inside, isFalse, reason: 'the microphone is off');
      });

  CurrentCall call() => store.state.call!;

  void news(CallState state, [EndReason? why]) => backend.say(
    CallUpdate(
      callId: 'k1',
      conversationId: 'c',
      state: state,
      checked: false,
      endReason: why,
    ),
  );

  /// Somebody calls, and this person says yes to everything.
  Future<void> talks(WidgetTester tester) async {
    news(CallState.ringing);
    await store.answerCall();
    await store.acceptNotice();
    news(CallState.connecting);
    await tester.pump();
    news(CallState.connected);
    await tester.pump();
  }

  check('no sound before both accepted, and one way in', (tester) async {
    news(CallState.ringing);
    await store.answerCall();
    await tester.pump();
    expect(audio.log, isEmpty);
    await store.acceptNotice();
    await tester.pump();
    expect(audio.log, ['ask']);
    news(CallState.connecting);
    await tester.pump();
    news(CallState.connected);
    await tester.pump();
    expect(audio.log, ['ask', 'join token-1 muted=false speaker=false']);
    store.endCall();
    await tester.pump();
    expect(audio.log.last, 'leave');
    expect(backend.asked, ['answer', 'notice true', 'join', 'end']);
  });

  check('the message `connecting` was lost', (tester) async {
    news(CallState.ringing);
    await store.answerCall();
    await store.acceptNotice();
    news(CallState.connected);
    await tester.pump();
    expect(audio.inside, isTrue);
  });

  check('speaker and mute, also before the sound is there', (tester) async {
    news(CallState.ringing);
    await store.answerCall();
    await store.acceptNotice();
    store.switchMute();
    audio.wait = Completer();
    news(CallState.connecting);
    await tester.pump();
    expect(audio.log.last, 'join token-1 muted=true speaker=false');
    store.switchSpeaker();
    audio.wait!.complete();
    await tester.pump();
    expect(audio.log.last, 'speaker true');
    store.switchMute();
    await tester.pump();
    expect(audio.log.last, 'mute false');
  });

  check('the other person hangs up', (tester) async {
    await talks(tester);
    news(CallState.ended, EndReason.hungUp);
    await tester.pump();
    expect(audio.inside, isFalse);
  });

  check('ended while it still joins', (tester) async {
    news(CallState.ringing);
    await store.answerCall();
    await store.acceptNotice();
    audio.wait = Completer();
    news(CallState.connecting);
    await tester.pump();
    store.endCall();
    audio.wait!.complete();
    await tester.pump();
    expect(audio.inside, isFalse);
  });

  check('the sound breaks and comes back', (tester) async {
    await talks(tester);
    audio.onChange!(CallSound.breaks);
    expect(call().reconnecting, isTrue);
    audio.onChange!(CallSound.flows);
    expect(call().reconnecting, isFalse);
    expect(call().noticeAgain, isTrue, reason: 'rule R3');
    await tester.pump(Store.noticeTime);
    expect(call().noticeAgain, isFalse);
  });

  check('the sound is lost: it goes in again with a new token', (tester) async {
    await talks(tester);
    audio.onChange!(CallSound.lost);
    expect(call().reconnecting, isTrue);
    audio.fails = 1;
    await tester.pump(Store.joinWait);
    expect(call().reconnecting, isTrue);
    await tester.pump(Store.joinWait);
    await tester.pump();
    expect(call().reconnecting, isFalse);
    expect(audio.log.last, 'join token-3 muted=false speaker=false');
  });

  check('only the connection to the server breaks: they still talk', (
    tester,
  ) async {
    await talks(tester);
    backend.online.value = false;
    expect(call().reconnecting, isFalse);
    expect(store.state.online, isFalse);
    expect(audio.inside, isTrue);
  });

  check('the server knows no such call any more', (tester) async {
    news(CallState.ringing);
    await store.answerCall();
    await store.acceptNotice();
    backend.unknown = true;
    news(CallState.connecting);
    await tester.pump();
    expect(call().over, isTrue);
  });

  check('no microphone: nobody is called, and the page says why', (
    tester,
  ) async {
    audio.allowed = false;
    store.startCall('c');
    await store.acceptNotice();
    expect((call().over, call().deaf), (true, true));
    expect(backend.asked, isEmpty);
    await tester.pump(Store.deafEndTime);
    expect(store.state.call, isNull);
  });

  check('no microphone: the caller does not wait', (tester) async {
    audio.allowed = false;
    news(CallState.ringing);
    await store.answerCall();
    await store.acceptNotice();
    expect((call().over, call().deaf), (true, true));
    expect(backend.asked, ['answer', 'end']);
  });

  check('a call that is over at once says why', (tester) async {
    backend.busy = true;
    store.startCall('c');
    await store.acceptNotice();
    expect((call().over, call().endReason), (true, EndReason.busy));
  });

  check('the app was closed in the middle of a call', (tester) async {
    news(CallState.connected);
    await tester.pump();
    expect(store.state.call, isNull);
  });
}

class _Calls extends HandBackend {
  final asked = <String>[];
  bool busy = false;
  bool unknown = false;
  int _tokens = 0;

  CallState _say(String what, CallState state) {
    asked.add(what);
    return state;
  }

  @override
  Future<StartedCall> startCall(NewCall call) async => StartedCall(
    callId: 'k1',
    state: _say('start', busy ? CallState.ended : CallState.ringing),
  );

  @override
  Future<CallInfo> callInfo(String callId) async => const CallInfo(
    state: CallState.ended,
    endReason: EndReason.busy,
    otherAccountId: 'them',
  );

  @override
  Future<CallState> answerCall(String callId) async =>
      _say('answer', CallState.answered);

  @override
  Future<CallState> acceptNotice(String callId, {required bool accept}) async =>
      _say('notice $accept', CallState.connecting);

  @override
  Future<CallState> declineCall(String callId) async =>
      _say('decline', CallState.ended);

  @override
  Future<CallState> endCall(String callId) async =>
      _say('end', CallState.ended);

  @override
  Future<CallAccess> joinCall(String callId) async {
    asked.add('join');
    if (unknown) throw const BackendException('not_now');
    return CallAccess(livekitUrl: 'ws://x', livekitToken: 'token-${++_tokens}');
  }
}

class _Audio implements CallAudio {
  final log = <String>[];
  bool allowed = true;
  bool inside = false;

  /// So many tries go wrong.
  int fails = 0;
  Completer<void>? wait;
  void Function(CallSound sound)? onChange;

  @override
  bool get tellsBreaks => true;

  @override
  Future<bool> mayListen() async {
    log.add('ask');
    return allowed;
  }

  @override
  Future<void> join(
    CallAccess access, {
    required bool muted,
    required bool speaker,
    required void Function(CallSound sound) onChange,
  }) async {
    log.add('join ${access.livekitToken} muted=$muted speaker=$speaker');
    await wait?.future;
    if (fails-- > 0) throw const NoSound();
    inside = true;
    this.onChange = onChange;
  }

  @override
  Future<void> mute({required bool on}) async => log.add('mute $on');

  @override
  Future<void> speaker({required bool on}) async => log.add('speaker $on');

  @override
  Future<void> leave() async {
    if (inside) log.add('leave');
    inside = false;
  }
}
