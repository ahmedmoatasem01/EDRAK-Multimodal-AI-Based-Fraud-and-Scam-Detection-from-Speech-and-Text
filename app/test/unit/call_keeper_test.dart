import 'dart:async';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/call_keeper.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/platform/call_phone.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../call_phone.dart';
import '../hand_backend.dart';
import '../still_store.dart';

/// Task 7.4: what the phone hears of a call, and what the app does when the person touched the phone's own line.
void main() {
  late _Server server;
  late TestCallPhone phone;
  late Store store;
  late AccountHere account;

  /// The names come with a connection.
  Future<void> loaded(WidgetTester tester) async {
    server.online
      ..value = false
      ..value = true;
    await tester.pump();
  }

  void check(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        server = _Server();
        phone = TestCallPhone();
        final app = ProviderContainer(
          overrides: [
            backendProvider.overrideWithValue(server),
            callPhoneProvider.overrideWithValue(phone),
            onPhoneProvider.overrideWithValue(MemoryPhone()),
          ],
        );
        app.listen(callKeeperProvider, (_, _) {});
        store = app.read(storeProvider.notifier);
        account = app.read(accountHereProvider.notifier);
        await loaded(tester);
        phone.did.clear();
        await body(tester);
        app.dispose();
        await tester.pump(const Duration(minutes: 1));
      });

  Future<void> news(WidgetTester tester, CallState state) async {
    server.say(
      CallUpdate(
        callId: 'k1',
        conversationId: 'c',
        state: state,
        checked: false,
        endReason: state == CallState.ended ? EndReason.hungUp : null,
      ),
    );
    await tester.pump();
  }

  check('it rings, they talk, it ends: once each', (tester) async {
    await news(tester, CallState.ringing);
    await news(tester, CallState.ringing);
    await store.answerCall();
    await tester.pump();
    await store.acceptNotice();
    await news(tester, CallState.connecting);
    await news(tester, CallState.connected);
    store.switchMute();
    await news(tester, CallState.ended);
    await tester.pump(const Duration(seconds: 3));
    expect(phone.did, [
      'ring k1 Omar?',
      'talk k1 Omar?',
      'talk k1 Omar? since',
      'mute k1 true',
      'end k1',
    ]);
  });

  check('after a sign-out the next person gets their calls', (tester) async {
    account.change(here: false);
    await tester.pump(const Duration(milliseconds: 1));
    phone.given.add((CallWish.answered, 'k1'));
    account.change(here: true);
    await tester.pump(const Duration(milliseconds: 1));
    await loaded(tester);
    expect(server.expected, ['k1']);
    phone.given.add((CallWish.rings, 'k2'));
    expect(server.expected, ['k1', 'k2']);
  });

  check('answered on the line of the phone', (tester) async {
    await news(tester, CallState.ringing);
    phone.given.add((CallWish.answered, 'k1'));
    await tester.pump();
    expect(store.state.call!.state, CallState.answered);
    expect(store.state.call!.noticeOpen, isTrue, reason: 'rule R3');
    expect(server.asked, ['answer']);
  });

  check('answered before the app knew of it', (tester) async {
    phone.given.add((CallWish.answered, 'k1'));
    await tester.pump();
    expect(server.asked, isEmpty);
    await news(tester, CallState.ringing);
    expect(store.state.call!.state, CallState.answered);
    expect(server.asked, ['answer']);
  });

  check('a call that only the phone knows brings the connection back', (
    tester,
  ) async {
    phone.given.add((CallWish.rings, 'k1'));
    expect(server.expected, ['k1']);
    phone.given.add((CallWish.answered, 'k1'));
    expect(server.expected, ['k1', 'k1']);
  });

  check('muted here, and on the page of the phone', (tester) async {
    await news(tester, CallState.ringing);
    await store.answerCall();
    await store.acceptNotice();
    await news(tester, CallState.connected);
    store.switchMute();
    await tester.pump();
    expect(phone.did.last, 'mute k1 true');
    // An iPhone says it again.
    phone.given.add((CallWish.muted, 'k1'));
    await tester.pump();
    expect(store.state.call!.muted, isTrue);
    phone
      ..did.clear()
      ..given.add((CallWish.unmuted, 'k1'));
    await tester.pump();
    expect(store.state.call!.muted, isFalse);
    expect(phone.did, isEmpty, reason: 'the phone knows it already');
  });

  /// Rule R3, the row of the iPhone.
  Future<void> answeredElsewhere(WidgetTester tester) async {
    phone.heard = Completer();
    await news(tester, CallState.ringing);
    phone.given.add((CallWish.answered, 'k1'));
    await tester.pump();
  }

  check('the notice is read where our page cannot show', (tester) async {
    await answeredElsewhere(tester);
    expect(phone.did.last, 'speak ${Texts.noticeNotChecked}');
    await tester.pump(const Duration(seconds: 5));
    expect(server.asked, ['answer'], reason: 'no yes before the end of it');
    phone.heard!.complete(true);
    await tester.pump();
    expect(server.asked, ['answer', 'notice true']);
  });

  check('hanging up while it is read means no', (tester) async {
    await answeredElsewhere(tester);
    phone.given.add((CallWish.hungUp, 'k1'));
    phone.heard!.complete(false);
    await tester.pump();
    expect(server.asked, ['answer', 'end']);
  });

  check('our page came and asked while it was read', (tester) async {
    await answeredElsewhere(tester);
    await store.acceptNotice();
    await tester.pump();
    expect(phone.did.last, 'hush');
    phone.heard!.complete(true);
    await tester.pump();
    expect(server.asked, ['answer', 'notice true']);
  });

  check('another call than the one that was answered only rings', (
    tester,
  ) async {
    phone.given.add((CallWish.answered, 'k0'));
    await news(tester, CallState.ringing);
    expect(store.state.call!.state, CallState.ringing);
  });

  check('declined on the line of the phone', (tester) async {
    await news(tester, CallState.ringing);
    phone.given.add((CallWish.declined, 'k1'));
    await tester.pump();
    expect(store.state.call!.over, isTrue);
    expect(server.asked, ['decline']);
    expect(phone.did.last, 'end k1');
  });

  check('declined before the app knew of it', (tester) async {
    phone.given.add((CallWish.declined, 'k1'));
    await news(tester, CallState.ringing);
    expect(store.state.call, isNull, reason: 'it does not ring again');
  });

  check('hung up on the line of the phone', (tester) async {
    await news(tester, CallState.ringing);
    await store.answerCall();
    await store.acceptNotice();
    await news(tester, CallState.connected);
    phone.given.add((CallWish.hungUp, 'k1'));
    await tester.pump();
    expect(store.state.call!.over, isTrue);
    expect(server.asked.last, 'end');
    // An old line, after the app forgot the call.
    await tester.pump(const Duration(seconds: 3));
    phone
      ..did.clear()
      ..given.add((CallWish.hungUp, 'k1'));
    await tester.pump();
    expect(phone.did, ['end k1']);
  });

  check('my own call needs no ringing', (tester) async {
    store.startCall('c');
    await tester.pump();
    expect(phone.did, isEmpty, reason: 'the notice is still open');
    await store.acceptNotice();
    await tester.pump();
    expect(phone.did, ['talk k1 Omar?']);
    store.endCall();
    await tester.pump();
    expect(phone.did.last, 'end k1');
  });

  testWidgets('the phone knows the names, and forgets them', (tester) async {
    server = _Server();
    phone = TestCallPhone();
    final app = ProviderContainer(
      overrides: [
        backendProvider.overrideWithValue(server),
        callPhoneProvider.overrideWithValue(phone),
        onPhoneProvider.overrideWithValue(MemoryPhone()),
      ],
    );
    app
      ..listen(callKeeperProvider, (_, _) {})
      ..read(storeProvider);
    await loaded(tester);
    expect(phone.did, ['know Omar?']);
    app.dispose();
    await tester.pump(const Duration(minutes: 1));
  });
}

class _Server extends HandBackend {
  final asked = <String>[];

  CallState _say(String what, CallState state) {
    asked.add(what);
    return state;
  }

  @override
  Future<List<Contact>> contacts() async => const [
    Contact(
      accountId: 'them',
      displayName: 'Omar',
      savedName: null,
      verifiedBusiness: false,
      officialDomains: [],
      blocked: false,
      conversationId: 'c',
    ),
  ];

  @override
  Future<List<Conversation>> conversations() async => const [
    Conversation(
      conversationId: 'c',
      accountId: 'them',
      deliveredUpTo: 0,
      readUpTo: 0,
    ),
  ];

  @override
  Future<StartedCall> startCall(NewCall call) async =>
      StartedCall(callId: 'k1', state: _say('start', CallState.ringing));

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
}
