import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/platform/note_microphone.dart';
import 'package:edrak/platform/pushes.dart';
import 'package:edrak/platform/warning_signal.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../hand_backend.dart';
import '../test_signal.dart';

void main() {
  void byHand(
    String name,
    Future<void> Function(WidgetTester tester, HandBackend backend, Store store)
    body,
  ) => testWidgets(name, (tester) async {
    final backend = HandBackend();
    final container = ProviderContainer(
      overrides: [backendProvider.overrideWithValue(backend)],
    );
    await body(tester, backend, container.read(storeProvider.notifier));
    container.dispose();
    await tester.pump();
  });

  Chat chatOf(Store store) => store.state.chats['c']!;

  group('every script reaches its end through the store', () {
    for (final script in Script.values) {
      testWidgets(script.label, (tester) async {
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(tester.binding.clock.now),
          ],
        );
        container
          ..read(scriptProvider.notifier).play(script)
          ..listen(storeProvider, (_, _) {})
          ..listen(scriptedPersonProvider, (_, _) {});
        final backend = container.read(backendProvider) as FakeBackend;
        final store = container.read(storeProvider.notifier);
        for (var i = 0; i < 2400 && !backend.finished.value; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          store
            ..answerCall().ignore()
            ..acceptNotice().ignore();
        }
        expect(backend.finished.value, isTrue);
        await tester.pump(const Duration(seconds: 15));

        final data = container.read(storeProvider);
        expect(data.loaded, isTrue);
        expect(data.online, isTrue);
        expect(data.me?.displayName, 'Nour Hassan');
        expect(data.chats, hasLength(script == Script.empty ? 0 : isPositive));
        for (final chat in data.chats.values) {
          expect(data.personOf(chat), isNotNull);
          final seqs = [for (final line in chat.lines) line.seq];
          expect(seqs, isNot(contains(null)), reason: 'all lines are sent');
          expect(seqs, [...seqs.nonNulls]..sort());
          expect(seqs.toSet(), hasLength(seqs.length));
          for (final line in chat.lines) {
            expect(line.state, LineState.sent);
            expect(chat.checkOf(line), isNot(CheckState.waiting));
          }
        }
        // Every written line of the script is there, mine and theirs.
        for (final name in script.conversations) {
          final golden = GoldenConversation(name);
          final said = {
            for (final step in golden.steps)
              if (!step.late && (step.channel == 'chat')) step.eventId,
          };
          expect({
            for (final line in data.chats[golden.id]!.lines)
              if (line.text != null) line.eventId,
          }, said);
          expect(
            data.chats[golden.id]!.level,
            Decision.fromJson({
              ...golden.steps.last.decision,
              'conversation_id': golden.id,
              'event_id': golden.steps.last.eventId,
              'decision_seq': 1,
              'decided_at': 0,
            }).level,
          );
        }
        container.dispose();
        await tester.pump();
      });
    }
  });

  byHand('a repeated item changes nothing and is acknowledged again', (
    tester,
    backend,
    store,
  ) async {
    backend
      ..say(message(1))
      ..say(message(1));
    expect(chatOf(store).lines, hasLength(1));
    // First it is saved.
    expect(backend.sent.whereType<Ack>(), isEmpty);
    await tester.pump();
    expect(backend.sent.whereType<Ack>().expand((ack) => ack.itemIds), [
      'm1',
      'm1',
    ]);
  });

  byHand('a name stays with its chat after the account was deleted', (
    tester,
    backend,
    store,
  ) async {
    Contact person(String id, String name) => Contact(
      accountId: id,
      displayName: name,
      savedName: null,
      verifiedBusiness: false,
      officialDomains: const [],
      blocked: false,
      conversationId: null,
    );
    void comesBack() {
      backend.online.value = false;
      backend.online.value = true;
    }

    backend.people = [person('omar', 'Omar'), person('mona', 'Mona')];
    comesBack();
    await tester.pump();
    // The list of people can arrive before the item that says why he is not in it.
    backend.people = [person('mona', 'Mona Adel')];
    comesBack();
    await tester.pump();
    backend.say(const ContactGoneItem(itemId: 'g', accountId: 'omar'));
    expect(store.state.people['omar']?.displayName, 'Omar');
    expect(store.state.people['mona']?.displayName, 'Mona Adel');
    expect(store.state.gone, {'omar'});
  });

  byHand('the ticks never go back', (tester, backend, store) async {
    void status(int delivered, int read) => backend.say(
      ChatStatus(conversationId: 'c', deliveredUpTo: delivered, readUpTo: read),
    );
    backend.say(message(1));
    status(5, 3);
    status(4, 4);
    status(2, 1);
    expect((chatOf(store).deliveredUpTo, chatOf(store).readUpTo), (5, 4));
  });

  byHand('what I read is said again after a break', (
    tester,
    backend,
    store,
  ) async {
    backend
      ..say(message(1))
      ..say(message(2));
    store
      ..markSeen('c')
      ..markSeen('c');
    List<int> reads() => [
      for (final one in backend.sent.whereType<Read>()) one.upToSeq,
    ];
    expect(reads(), [2]);
    // Nobody knows whether the last one arrived.
    backend.online
      ..value = false
      ..value = true;
    expect(reads(), [2, 2]);
    backend.online.value = false;
    backend.say(message(3));
    store.markSeen('c');
    expect(reads(), [2, 2]);
    backend.online.value = true;
    expect(reads(), [2, 2, 3]);
  });

  byHand('messages stand in the order of their numbers', (
    tester,
    backend,
    store,
  ) async {
    store.send('c', 'mine');
    backend
      ..say(message(3))
      ..say(message(1));
    expect([for (final line in chatOf(store).lines) line.seq], [1, 3, null]);
  });

  byHand('a missed scam is feedback, or a report without a decision', (
    tester,
    backend,
    store,
  ) async {
    backend.online
      ..value = false
      ..value = true;
    backend
      ..say(message(1))
      ..say(message(2))
      ..say(decision(1, Level.safe));
    store.reportMissedScam('c', 'e1', clientId: 'x').ignore();
    final feedback = backend.sent.whereType<SendFeedback>().single;
    expect(feedback.kind, FeedbackKind.reportMissedScam);
    expect(feedback.cardId, 'card-e1');
    expect(backend.reports, isEmpty);

    await store.reportMissedScam('c', 'e2', clientId: 'y');
    final report = backend.reports.single;
    expect(report.kind, ReportKind.missedScam);
    expect((report.clientId, report.eventId), ('y', 'e2'));

    backend.online.value = false;
    await expectLater(
      store.reportMissedScam('c', 'e1', clientId: 'z'),
      throwsA(isA<OfflineException>()),
    );
    await tester.pump(const Duration(seconds: 40));
  });

  byHand('a report that the server refuses ends, and is not sent again', (
    tester,
    backend,
    store,
  ) async {
    backend.online
      ..value = false
      ..value = true;
    backend
      ..say(message(1))
      ..say(decision(1, Level.safe));
    final refused = expectLater(
      store.reportMissedScam('c', 'e1', clientId: 'x'),
      throwsA(isA<BackendException>()),
    );
    final sent = backend.sent.whereType<SendFeedback>().single;
    backend.say(Rejected(clientId: sent.clientId, code: RejectCode.badRequest));
    await refused;
    backend.online
      ..value = false
      ..value = true;
    expect(backend.sent.whereType<SendFeedback>(), hasLength(1));
    await tester.pump(const Duration(seconds: 40));
  });

  byHand('a late decision never replaces a newer one', (
    tester,
    backend,
    store,
  ) async {
    backend
      ..say(message(1))
      ..say(decision(5, Level.warn))
      ..say(decision(4, Level.safe));
    expect(chatOf(store).level, Level.warn);
  });

  byHand('a decision after feedback leaves the facts of the message', (
    tester,
    backend,
    store,
  ) async {
    backend
      ..say(message(1))
      ..say(decision(1, Level.warn))
      ..say(decision(2, Level.helpNow, checked: null));
    final chat = chatOf(store);
    expect(chat.level, Level.helpNow);
    expect(chat.checkOf(chat.lines.single), CheckState.checked);
  });

  byHand('without a decision a message says "Not checked" after 10 seconds', (
    tester,
    backend,
    store,
  ) async {
    backend
      ..say(message(1))
      ..say(message(2, note: const VoiceNote(noteId: 'n', durationS: 4)));
    CheckState check(int index) =>
        chatOf(store).checkOf(chatOf(store).lines[index]);
    await tester.pump(const Duration(seconds: 9));
    expect(check(0), CheckState.waiting);
    await tester.pump(const Duration(seconds: 2));
    expect(check(0), CheckState.notChecked);
    expect(check(1), CheckState.waiting);
    await tester.pump(const Duration(seconds: 20));
    expect(check(1), CheckState.notChecked);
    // A later decision replaces it.
    backend.say(decision(1, Level.safe));
    expect(check(0), CheckState.checked);
  });

  byHand('a closed card stays closed until there is something new', (
    tester,
    backend,
    store,
  ) async {
    backend.say(decision(1, Level.warn));
    store.hideWarning('c');
    backend.say(decision(2, Level.warn, event: 'e2'));
    expect(chatOf(store).hidden, isTrue);
    expect(chatOf(store).level, Level.warn);
    backend.say(decision(3, Level.warn, event: 'e3', object: 'MONEY'));
    expect(chatOf(store).hidden, isFalse);
    store.hideWarning('c');
    backend.say(
      decision(4, Level.warn, event: 'e4', object: 'MONEY', loud: true),
    );
    expect(chatOf(store).hidden, isFalse);
    store.hideWarning('c');
    backend.say(decision(5, Level.helpNow, event: 'e5', object: 'MONEY'));
    expect(chatOf(store).hidden, isFalse);
  });

  testWidgets('a new message has a line while nobody looks at the app', (
    tester,
  ) async {
    final backend = HandBackend();
    final pushes = _Pushes();
    // The message with this number is sent in this minute.
    var now = DateTime.utc(2026, 1, 1, 0, 1, 2);
    final phone = ProviderContainer(
      overrides: [
        backendProvider.overrideWithValue(backend),
        pushesProvider.overrideWithValue(pushes),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    final store = phone.read(storeProvider.notifier);
    void comes(int seq) {
      now = DateTime.utc(2026, 1, 1, 0, seq, 2);
      backend.say(message(seq));
    }

    void app(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    app([AppLifecycleState.resumed]);
    comes(1);
    // The bar of the phone lies over the app, which can still be seen.
    app([AppLifecycleState.inactive]);
    comes(2);
    expect(pushes.shown, isEmpty);

    app([AppLifecycleState.hidden, AppLifecycleState.paused]);
    comes(3);
    expect(pushes.shown, ['c']);
    // The same one again after a break of the connection.
    comes(3);
    expect(pushes.shown, ['c']);

    // The line of a warning that nobody saw stays, until the chat was read.
    backend.say(decision(3, Level.warn));
    comes(4);
    expect(pushes.shown, ['c', 'c warned']);
    store.markSeen('c');
    comes(5);
    expect(pushes.shown, ['c', 'c warned', 'c']);

    // It waited at the server, which sent a push by then.
    now = DateTime.utc(2026, 1, 1, 0, 6, 11);
    backend.say(message(6));
    expect(pushes.shown, hasLength(3));

    app([AppLifecycleState.hidden, AppLifecycleState.inactive]);
    app([AppLifecycleState.resumed]);
    comes(7);
    expect(pushes.shown, hasLength(3));
    phone.dispose();
    await tester.pump();
  });

  test('many messages of a chat at once are one sound', () {
    final start = DateTime.utc(2026);
    DateTime after(int seconds) => start.add(Duration(seconds: seconds));
    final sound = OneSound();
    expect(sound.mayShow('a', start), isTrue);
    expect(sound.mayShow('a', after(9)), isFalse);
    expect(sound.mayShow('b', after(9)), isTrue);
    expect(sound.mayShow('a', after(10)), isTrue);
    // The person looked at the app, and its lines are gone.
    sound.clear();
    expect(sound.mayShow('a', after(11)), isTrue);
  });

  group('the sound of a warning', () {
    final now = DateTime.utc(2026, 5, 1, 12);
    late HandBackend backend;
    late TestSignal signal;
    late ProviderContainer phone;
    late _Microphone microphone;

    setUp(() {
      backend = HandBackend();
      signal = TestSignal();
      microphone = _Microphone();
      phone = ProviderContainer(
        overrides: [
          backendProvider.overrideWithValue(backend),
          clockProvider.overrideWithValue(() => now),
          warningSignalProvider.overrideWithValue(signal),
          noteMicrophoneProvider.overrideWithValue(microphone),
        ],
      )..listen(storeProvider, (_, _) {});
    });
    tearDown(() => phone.dispose());

    void warns(int seq, {Level level = Level.warn, int ago = 0}) => backend.say(
      decision(
        seq,
        level,
        checked: null,
        loud: true,
        at: now.subtract(Duration(seconds: ago)),
      ),
    );

    test('only when the server asks for it, and only for a warning', () {
      warns(1, level: Level.caution);
      backend.say(decision(2, Level.warn, checked: null, at: now));
      expect(signal.given, isEmpty);
      warns(3);
      expect(signal.given, ['sound vibrate']);
    });

    test('not for an old one, by the clock of the server', () {
      warns(1, ago: 31);
      expect(signal.given, isEmpty);
      warns(2, ago: 29);
      expect(signal.given, hasLength(1));
      // This phone is ten minutes behind.
      backend.say(
        Ready(
          accountId: 'me',
          serverTime: now.add(const Duration(minutes: 10)),
        ),
      );
      warns(3);
      expect(signal.given, hasLength(1));
      warns(4, ago: -595);
      expect(signal.given, hasLength(2));
    });

    test('that it was seen is told by the clock of the server too', () {
      backend.say(
        Ready(
          accountId: 'me',
          serverTime: now.add(const Duration(minutes: 10)),
        ),
      );
      phone
          .read(storeProvider.notifier)
          .feedback(decision(1, Level.warn).decision, FeedbackKind.displayed);
      expect(
        backend.sent.whereType<SendFeedback>().single.at,
        now.add(const Duration(minutes: 10)).toUtc(),
      );
    });

    test('not for one that is not the newest', () {
      backend.say(decision(5, Level.safe, checked: null, at: now));
      warns(4);
      expect(signal.given, isEmpty);
    });

    test('nobody else hears it while a voice note is recorded', () {
      microphone.listens = true;
      warns(1);
      expect(signal.given, ['vibrate']);
    });

    test('a call has a tone of its own, and lines for a locked phone', () {
      void call(CallState state) => backend.say(
        CallUpdate(
          callId: 'k1',
          conversationId: 'c',
          state: state,
          checked: true,
          endReason: state == CallState.ended ? EndReason.hungUp : null,
        ),
      );
      void loud(int seq, String chat, {required bool fullScreen}) =>
          backend.say(
            decision(
              seq,
              Level.warn,
              checked: null,
              loud: true,
              fullScreen: fullScreen,
              chat: chat,
              at: now,
            ),
          );
      call(CallState.ringing);
      call(CallState.connected);
      loud(1, 'c', fullScreen: true);
      expect(signal.given, [
        'k1: Hang up / They want your code. tone vibrate fill',
      ]);
      // A warning about somebody else opens no page over the lock.
      loud(2, 'd', fullScreen: false);
      expect(
        signal.given.last,
        'k1: Check this chat before you reply /  tone vibrate',
      );
      call(CallState.ended);
      loud(3, 'c', fullScreen: false);
      expect(signal.given.last, 'sound vibrate');
    });
  });

  byHand('an opened chat gets the decision that this phone missed', (
    tester,
    backend,
    store,
  ) async {
    await store.lookAt('c');
    expect(store.state.chats, isEmpty);
    backend.newest['c'] = decision(7, Level.warn).decision;
    await store.lookAt('c');
    expect(chatOf(store).level, Level.warn);
    expect(store.state.alerts, hasLength(1));
    // The same one, on its way in the queue, changes nothing.
    backend.say(decision(7, Level.warn));
    expect(store.state.alerts, hasLength(1));
    // An older answer neither.
    backend.newest['c'] = decision(6, Level.safe).decision;
    await store.lookAt('c');
    expect(chatOf(store).level, Level.warn);
  });

  byHand('Shield gets one row for each new warning', (
    tester,
    backend,
    store,
  ) async {
    backend
      ..say(decision(1, Level.caution))
      ..say(decision(2, Level.caution, event: 'e2'));
    expect(store.state.alerts, hasLength(1));
    expect(store.state.newAlert, isFalse, reason: 'a quiet note has no dot');
    backend.say(decision(3, Level.warn, event: 'e3'));
    expect(store.state.alerts, hasLength(2));
    expect(store.state.newAlert, isTrue);
    store.seeAlerts();
    expect(store.state.newAlert, isFalse);

    // The first reason goes back and forth between two requests.
    backend
      ..say(decision(4, Level.warn, event: 'e4', object: 'CARD'))
      ..say(decision(5, Level.warn, event: 'e5'))
      ..say(decision(6, Level.warn, event: 'e6', object: 'CARD'));
    expect(store.state.alerts, hasLength(3));
  });

  byHand('an unsent message goes out again with the same id', (
    tester,
    backend,
    store,
  ) async {
    backend.online.value = false;
    store.send('c', 'hello');
    expect(backend.sent, isEmpty);
    await tester.pump(const Duration(minutes: 5));
    expect(chatOf(store).lines.single.state, LineState.sending);
    backend.online.value = true;
    backend.online.value = false;
    backend.online.value = true;
    final sent = backend.sent.whereType<SendMessage>().toList();
    expect(sent, hasLength(2));
    expect(sent.first.clientId, sent.last.clientId);
    backend.say(
      Accepted(
        clientId: sent.first.clientId,
        eventId: 'e1',
        seq: 1,
        at: DateTime.utc(2026),
      ),
    );
    expect(chatOf(store).lines.single.state, LineState.sent);
    backend.say(decision(1, Level.safe));
  });

  byHand('a refused or unanswered message can be sent again', (
    tester,
    backend,
    store,
  ) async {
    store.send('c', 'hello');
    final id = chatOf(store).lines.single.id;
    backend.say(Rejected(clientId: id, code: RejectCode.slowDown));
    expect(chatOf(store).lines.single.state, LineState.failed);
    store.sendAgain('c', id);
    expect(chatOf(store).lines.single.state, LineState.sending);
    await tester.pump(const Duration(seconds: 31));
    expect(chatOf(store).lines.single.state, LineState.failed);
  });

  byHand('unread counts their messages only, and read goes out once', (
    tester,
    backend,
    store,
  ) async {
    backend
      ..say(message(1))
      ..say(message(2));
    expect(chatOf(store).unread, 2);
    backend.online.value = false;
    store.markSeen('c');
    expect(chatOf(store).unread, 0);
    backend.online.value = true;
    store.markSeen('c');
    expect(backend.sent.whereType<Read>().map((read) => read.upToSeq), [2]);
    backend
      ..say(decision(1, Level.safe))
      ..say(decision(2, Level.safe, event: 'e2'));
  });

  byHand('feedback goes out until it is saved', (tester, backend, store) async {
    backend.online.value = false;
    store.feedback(decision(1, Level.warn).decision, FeedbackKind.dismiss);
    backend.online.value = true;
    final feedback = backend.sent.whereType<SendFeedback>().single;
    backend
      ..say(FeedbackSaved(clientId: feedback.clientId))
      ..online.value = false
      ..online.value = true;
    expect(backend.sent.whereType<SendFeedback>(), hasLength(1));
  });

  byHand('typing ends by itself', (tester, backend, store) async {
    backend.say(const Typing(conversationId: 'c', on: true));
    expect(chatOf(store).typing, isTrue);
    await tester.pump(const Duration(seconds: 7));
    expect(chatOf(store).typing, isFalse);
  });

  byHand('without a connection nothing counts as checking', (
    tester,
    backend,
    store,
  ) async {
    backend.online.value = false;
    expect(store.state.checking.chats, PartState.off);
  });
}

class _Microphone implements NoteMicrophone {
  @override
  bool listens = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Pushes extends NoPushes {
  final shown = <String>[];

  @override
  Future<void> show(String conversationId, {required bool warned}) async =>
      shown.add(warned ? '$conversationId warned' : conversationId);
}
