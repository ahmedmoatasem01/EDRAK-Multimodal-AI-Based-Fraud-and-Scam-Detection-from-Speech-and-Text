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
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:async';

/// A back end that does only what the test says.
class HandBackend implements Backend {
  final _messages = StreamController<ServerMessage>.broadcast(sync: true);
  final sent = <PhoneMessage>[];

  @override
  final ValueNotifier<bool> online = ValueNotifier(true);

  @override
  Stream<ServerMessage> get messages => _messages.stream;

  void say(ServerMessage message) => _messages.add(message);

  @override
  void start() {}

  @override
  Future<void> close() => _messages.close();

  @override
  bool send(PhoneMessage message) {
    if (online.value) sent.add(message);
    return online.value;
  }

  final reports = <Report>[];

  @override
  Future<void> report(Report report) async => reports.add(report);

  /// The other requests get no answer.
  @override
  dynamic noSuchMethod(Invocation invocation) => throw const OfflineException();
}

const _ui = DecisionUi(
  sound: false,
  vibrate: false,
  fullScreen: false,
  protectionNotice: false,
  badges: [],
  showToOtherParty: false,
);
const _loud = DecisionUi(
  sound: true,
  vibrate: true,
  fullScreen: false,
  protectionNotice: false,
  badges: [],
  showToOtherParty: false,
);

DecisionItem decision(
  int seq,
  Level level, {
  String event = 'e1',
  String object = 'OTP',
  bool? checked = true,
  bool loud = false,
}) => DecisionItem(
  itemId: 'd$seq',
  decision: Decision(
    conversationId: 'c',
    eventId: event,
    cardId: 'card-$event',
    revision: 0,
    decisionSeq: seq,
    decidedAt: DateTime.utc(2026),
    level: level,
    reason: level == Level.safe
        ? null
        : Reason(template: 'warn:request', facts: {'object_type': object}),
    help: null,
    ui: loud ? _loud : _ui,
    slots: [
      Slot(
        slotId: object,
        action: null,
        objectType: null,
        status: 'pending',
        level: level,
      ),
    ],
    text: '',
    checked: checked,
  ),
);

MessageItem message(int seq, {String? event, VoiceNote? note}) => MessageItem(
  itemId: 'm$seq',
  eventId: event ?? 'e$seq',
  conversationId: 'c',
  seq: seq,
  from: 'them',
  channel: note == null ? MessageChannel.chat : MessageChannel.voiceNote,
  sentAt: DateTime.utc(2026, 1, 1, 0, seq),
  text: note == null ? 'hello $seq' : null,
  note: note,
);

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
    expect(backend.sent.whereType<Ack>().map((ack) => ack.itemIds.single), [
      'm1',
      'm1',
    ]);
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
