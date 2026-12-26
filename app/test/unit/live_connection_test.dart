import 'dart:async';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/data/repositories/live_connection.dart';
import 'package:edrak/data/repositories/server_backend.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../memory_server.dart';
import '../still_store.dart';

/// Task 5.1, with a clock that the test moves. The same against the running server: `integration_test/break_test.dart`.
void main() {
  late MemoryServer server;
  late MemoryPhone phone;
  late ServerBackend backend;
  late List<ServerMessage> messages;
  late List<bool> online;

  setUp(() {
    server = MemoryServer();
    phone = MemoryPhone();
    messages = [];
    online = [];
    backend = ServerBackend(
      url: 'https://edrak.example',
      phone: phone,
      version: () async => '0.1.0',
      adapter: server,
      socket: server.connect,
    );
    backend.messages.listen(messages.add);
    backend.online.addListener(() => online.add(backend.online.value));
  });

  /// Lets everything happen that needs no time. The requests go through timers of no length.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(Duration.zero);
    }
  }

  Future<void> done(WidgetTester tester, Future<void> work) async {
    var over = false;
    final end = work.whenComplete(() => over = true);
    await settle(tester);
    expect(over, isTrue);
    await end;
  }

  Future<void> signIn() =>
      backend.verifyEmail(email: 'nour@mail.example', code: '135790');

  /// Somebody who signed in and is connected.
  Future<MemorySocket> connected(WidgetTester tester) async {
    addTearDown(() => unawaited(backend.close()));
    backend.start();
    await done(tester, signIn());
    await settle(tester);
    expect(online, [true]);
    return server.sockets.single;
  }

  testWidgets('says hello with the token in the message only', (tester) async {
    addTearDown(() => unawaited(backend.close()));
    backend.start();
    await tester.pump(const Duration(minutes: 1));
    expect(server.sockets, isEmpty, reason: 'nobody has signed in');
    expect(server.requests, isEmpty);

    await done(tester, signIn());
    await settle(tester);
    final socket = server.sockets.single;
    expect('${socket.address}', 'wss://edrak.example/v1/ws');
    expect(socket.heard.single, {
      'type': 'hello',
      'token': 'access-1',
      'device_id': phone.values['device_id'],
      'app_version': '0.1.0',
      'protocol': 1,
    });
    expect(online, [true]);
    expect(messages.single, isA<Ready>());
  });

  testWidgets('asks every 25 seconds whether the server is there', (
    tester,
  ) async {
    final socket = await connected(tester);
    await tester.pump(LiveConnection.pingEvery * 3);
    expect(socket.types, ['hello', 'ping', 'ping', 'ping']);
    expect(online, [true]);
    expect(messages.length, 1, reason: 'a pong is nobody else’s business');
  });

  testWidgets('a network that is gone without a word', (tester) async {
    final socket = await connected(tester);
    server.silent = true;
    await tester.pump(LiveConnection.pingEvery);
    expect(online, [true]);
    await tester.pump(LiveConnection.patience);
    expect(online, [true, false]);
    expect(socket.closedByPhone, isTrue);
    server.silent = false;
    await tester.pump(const Duration(seconds: 1));
    expect(online, [true, false, true]);
    expect(server.sockets.length, 2);
  });

  testWidgets('waits a little longer after each failure', (tester) async {
    final socket = await connected(tester);
    server.gone = true;
    socket.end();
    await settle(tester);
    expect(online, [true, false]);
    for (final wait in [...ServerBackend.retryWaits, 30, 30]) {
      final before = server.sockets.length;
      await tester.pump(Duration(milliseconds: wait * 1000 - 10));
      expect(server.sockets.length, before, reason: 'too early at $wait');
      await tester.pump(const Duration(milliseconds: 10));
      await settle(tester);
      expect(server.sockets.length, before + 1, reason: 'too late at $wait');
    }
    server.gone = false;
    await tester.pump(const Duration(seconds: 30));
    expect(online, [true, false, true]);

    // The next break starts with the short wait again.
    server.sockets.last.end();
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(online, [true, false, true, false, true]);
  });

  testWidgets('does not wait when the app comes back, or a request works', (
    tester,
  ) async {
    final socket = await connected(tester);
    server.gone = true;
    socket.end();
    // Now it waits 16 seconds.
    await tester.pump(const Duration(seconds: 16));
    server.gone = false;
    backend.wake();
    await settle(tester);
    expect(backend.online.value, isTrue);

    server.gone = true;
    server.sockets.last.end();
    await tester.pump(const Duration(seconds: 16));
    server.gone = false;
    await done(tester, backend.contacts());
    await settle(tester);
    expect(backend.online.value, isTrue);
  });

  testWidgets('asks at once when a request fails or the app comes back', (
    tester,
  ) async {
    final socket = await connected(tester);
    server.gone = true;
    await done(
      tester,
      expectLater(backend.contacts(), throwsA(isA<OfflineException>())),
    );
    expect(socket.types, ['hello', 'ping']);
    await tester.pump(LiveConnection.patience);
    expect(online, [true, false]);
    server.gone = false;
    await tester.pump(const Duration(seconds: 1));
    backend.wake();
    expect(server.sockets.last.types, ['hello', 'ping']);
  });

  testWidgets('gives the connection up while nobody looks at the app', (
    tester,
  ) async {
    final socket = await connected(tester);
    backend.rest();
    expect(socket.closedByPhone, isTrue);
    // Neither the time nor a request brings it back.
    await tester.pump(const Duration(minutes: 5));
    await done(tester, backend.contacts());
    await settle(tester);
    expect(server.sockets.length, 1);
    expect(online, [true], reason: 'nobody reads "No connection" for nothing');

    // The access token is too old by now.
    server.access = 'something newer';
    backend.wake();
    await settle(tester);
    expect(server.sockets.length, 3);
    expect(online, [true, false, true], reason: 'the store loads again');
  });

  testWidgets('says that there is no connection when it cannot come back', (
    tester,
  ) async {
    await connected(tester);
    backend.rest();
    server.silent = true;
    backend.wake();
    await tester.pump(ServerBackend.comeBack - const Duration(seconds: 1));
    expect(online, [true]);
    await tester.pump(const Duration(seconds: 1));
    expect(online, [true, false]);
  });

  testWidgets('comes back for a call that the phone knows of', (tester) async {
    await connected(tester);
    backend.rest();
    backend.expectCall('k1');
    await settle(tester);
    expect(server.sockets.length, 2);
    expect(server.sockets.last.closedByPhone, isFalse);
    // The call was over already, and nobody opened the app.
    await tester.pump(ServerBackend.callComes);
    expect(server.sockets.last.closedByPhone, isTrue);
  });

  testWidgets('stays connected during a call, and until its end', (
    tester,
  ) async {
    final socket = await connected(tester);
    void call(String state) => socket.say({
      'type': 'call',
      'call_id': 'k1',
      'conversation_id': 'chat',
      'state': state,
      'checked': false,
      if (state == 'ended') 'end_reason': 'hung_up',
    });

    call('ringing');
    await settle(tester);
    backend.rest();
    call('connected');
    await tester.pump(const Duration(minutes: 1));
    expect(socket.closedByPhone, isFalse, reason: 'a warning must get through');
    call('ended');
    await settle(tester);
    expect(messages.last, isA<CallUpdate>());
    expect(socket.closedByPhone, isTrue);

    // The app is in front when it ends.
    backend.wake();
    await settle(tester);
    server.after['/v1/calls'] = (200, '{"call_id": "k2", "state": "ringing"}');
    server.after['/v1/calls/k2/cancel'] = (200, '{"state": "ended"}');
    await done(
      tester,
      backend.startCall(
        const NewCall(clientId: 'c1', conversationId: 'chat', noticeOk: true),
      ),
    );
    await done(tester, backend.cancelCall('k2'));
    expect(server.sockets.last.closedByPhone, isFalse);
  });

  testWidgets('waits for the answer to the last message, and takes no others', (
    tester,
  ) async {
    final socket = await connected(tester);
    server.silent = true;
    const last = SendMessage(
      clientId: 'c1',
      conversationId: 'chat',
      text: 'on my way',
    );
    expect(backend.send(last), isTrue);
    backend.rest();
    expect(socket.closedByPhone, isFalse);
    socket.say({
      'type': 'item',
      'item_id': 'i1',
      'kind': 'contact.gone',
      'account_id': 'a1',
    });
    await settle(tester);
    expect(messages.whereType<ServerItem>(), isEmpty);
    socket.say({
      'type': 'accepted',
      'client_id': 'c1',
      'event_id': 'e1',
      'seq': 1,
      'at': 1.0,
    });
    await settle(tester);
    expect(messages.last, isA<Accepted>());
    expect(socket.closedByPhone, isTrue);
  });

  testWidgets('everything that the phone says goes out', (tester) async {
    final socket = await connected(tester);
    final said = <PhoneMessage>[
      const SendMessage(clientId: 'c1', conversationId: 'chat', text: 'hi'),
      const Ack(itemIds: ['i1']),
      const Read(conversationId: 'chat', upToSeq: 1),
      const SendTyping(conversationId: 'chat', on: true),
      for (final kind in FeedbackKind.values)
        SendFeedback(
          clientId: kind.name,
          cardId: 'card',
          revision: 0,
          slotId: 's1',
          kind: kind,
          at: DateTime.utc(2026),
        ),
    ];
    for (final one in said) {
      expect(backend.send(one), isTrue, reason: '${one.runtimeType}');
    }
    expect(socket.heard.skip(1), [for (final one in said) one.toJson()]);
  });

  testWidgets('does not wait for an answer for ever', (tester) async {
    final socket = await connected(tester);
    server.silent = true;
    backend
      ..send(
        const SendMessage(clientId: 'c1', conversationId: 'chat', text: 'hi'),
      )
      ..rest();
    await tester.pump(ServerBackend.lastAnswers);
    expect(socket.closedByPhone, isTrue);
  });

  testWidgets('a token that is too old is renewed at once', (tester) async {
    final socket = await connected(tester);
    server.access = 'something newer';
    socket.end();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(online, [true, false, true]);
    expect(server.sockets.map((one) => one.heard.first['token']), [
      'access-1',
      'access-1',
      'access-2',
    ]);
    expect(phone.values['refresh_token'], 'refresh-2');
  });

  testWidgets('a server that refuses every token is not asked without end', (
    tester,
  ) async {
    await connected(tester);
    // The renewal works, but the live connection does not take the new one.
    server.sockets.last.end();
    server.refuses = true;
    await tester.pump(const Duration(minutes: 5));
    expect(server.sockets.length, lessThan(30));
    server.refuses = false;
    await tester.pump(const Duration(seconds: 30));
    await settle(tester);
    expect(backend.online.value, isTrue);
  });

  for (final why in SignedOutWhy.values) {
    testWidgets('signed out while connected: ${why.name}', (tester) async {
      final socket = await connected(tester);
      final word = why == SignedOutWhy.otherPhone ? 'other_phone' : why.name;
      server.closed = word;
      socket
        ..say({'type': 'signed_out', 'why': word})
        ..end();
      await settle(tester);
      expect(messages.whereType<SignedOut>().single.why, why);
      expect(await ServerBackend.signedIn(phone), isFalse);
      expect(online, [true, false]);
      await tester.pump(const Duration(minutes: 2));
      expect(server.sockets.length, 1);
    });
  }

  testWidgets('signed out while the phone was away', (tester) async {
    final socket = await connected(tester);
    server.closed = 'other_phone';
    socket.end();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(messages.whereType<SignedOut>().single.why, SignedOutWhy.otherPhone);
    expect(await ServerBackend.signedIn(phone), isFalse);
  });

  testWidgets(
    'signing out ends the connection, the next person gets a new one',
    (tester) async {
      final socket = await connected(tester);
      await done(tester, backend.signOut());
      expect(socket.closedByPhone, isTrue);
      expect(online, [true, false]);
      socket.say({
        'type': 'typing',
        'conversation_id': 'c9dd6507-6b53-5ae5-ac19-c20d66804e6a',
        'on': true,
      });
      await tester.pump(const Duration(minutes: 1));
      expect(messages.length, 1, reason: 'nothing of the account before');
      expect(server.sockets.length, 1);
      await done(tester, signIn());
      await settle(tester);
      expect(online, [true, false, true]);
    },
  );

  testWidgets('somebody signs in while an older sign-in still connects', (
    tester,
  ) async {
    addTearDown(() => unawaited(backend.close()));
    // The server does not know it any more, and says so late.
    phone.values['refresh_token'] = 'refresh-0';
    server.waits['/v1/auth/refresh'] = Completer<void>();
    backend.start();
    await settle(tester);
    expect(server.paths, ['/v1/auth/refresh']);
    await done(tester, signIn());
    server.waits.remove('/v1/auth/refresh')!.complete();
    await settle(tester);
    await settle(tester);
    expect(online, [true]);
    expect(server.sockets.single.heard.first['token'], 'access-1');
    expect(messages.whereType<SignedOut>(), isEmpty);
    expect(phone.values['refresh_token'], 'refresh-1');
  });

  testWidgets('what this app cannot read changes nothing', (tester) async {
    final socket = await connected(tester);
    for (final text in [
      '{',
      '[]',
      'null',
      '{"type": "something.new"}',
      '{"type": "typing"}',
      [1, 2, 3],
    ]) {
      socket.sayText(text);
    }
    await settle(tester);
    expect(messages.length, 1);
    expect(online, [true]);
  });

  testWidgets('after closing nothing goes on', (tester) async {
    final socket = await connected(tester);
    await done(tester, backend.close());
    await tester.pump(const Duration(minutes: 2));
    expect(socket.closedByPhone, isTrue);
    expect(server.sockets.length, 1);
  });

  // --- Task 5.3 ---

  /// The app without its pages, on top of this server.
  Store storeOn(WidgetTester tester) {
    final container = ProviderContainer(
      overrides: [backendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
    container.listen(storeProvider, (_, _) {});
    return container.read(storeProvider.notifier);
  }

  testWidgets('a message whose answer got lost is stored once', (tester) async {
    final store = storeOn(tester);
    await connected(tester);
    server.losesAnswers = true;
    store.send('c', 'hello');
    await settle(tester);
    ChatLine line() => store.state.chats['c']!.lines.single;
    // It comes back again and again, and each time the answer is lost. The waits grow, also while requests work.
    for (final wait in [...ServerBackend.retryWaits, 30, 30, 30, 30]) {
      final before = server.sockets.length;
      await tester.pump(Duration(milliseconds: wait * 1000 - 10));
      expect(server.sockets.length, before, reason: 'too early at $wait');
      await tester.pump(const Duration(milliseconds: 10));
      await settle(tester);
      expect(server.sockets.length, before + 1, reason: 'too late at $wait');
    }
    int sent() => [
      for (final socket in server.sockets)
        ...socket.types.where((type) => type == 'message.send'),
    ].length;
    expect(sent(), 11);
    expect(line().state, LineState.sending);
    server.losesAnswers = false;
    await tester.pump(const Duration(seconds: 30));
    await settle(tester);
    expect(server.stored.length, 1);
    expect(server.stored.values.single['text'], 'hello');
    expect((line().state, line().seq), (LineState.sent, 1));
    // And not once more after the next break, which starts with the short wait again.
    final before = sent();
    await tester.pump(ServerBackend.steadyAfter);
    server.sockets.last.end();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(sent(), before);
  });

  testWidgets('what was written without a connection goes out in order', (
    tester,
  ) async {
    final store = storeOn(tester);
    final socket = await connected(tester);
    server.gone = true;
    socket.end();
    await settle(tester);
    for (var i = 0; i < 5; i++) {
      store.send('c', 'number $i');
    }
    await tester.pump(const Duration(minutes: 5));
    expect(store.state.chats['c']!.lines.map((line) => line.state).toSet(), {
      LineState.sending,
    }, reason: 'the line without a connection says it already');
    server.gone = false;
    await tester.pump(const Duration(seconds: 30));
    await settle(tester);
    expect(
      [for (final one in server.stored.values) one['text']],
      [for (var i = 0; i < 5; i++) 'number $i'],
    );
    expect(store.state.chats['c']!.lines.map((line) => line.state).toSet(), {
      LineState.sent,
    });
  });

  testWidgets('a message that is too long never leaves the phone', (
    tester,
  ) async {
    final store = storeOn(tester);
    final socket = await connected(tester);
    // One letter for the chat box, seven for the server.
    store
      ..send('c', '👨‍👩‍👧‍👦' * 600)
      ..send('c', '👍' * 4000);
    await settle(tester);
    expect(socket.types.where((type) => type == 'message.send').length, 1);
    expect(store.state.chats['c']!.lines.map((line) => line.state).toSet(), {
      LineState.failed,
      LineState.sent,
    });
    expect(online, [true]);
  });
}
