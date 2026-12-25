import 'dart:math';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../hand_backend.dart' show HandBackend, decision;

/// The order of warnings (task 3.4 and Appendix C): the highest `decision_seq` holds for the chat, whatever comes when.
void main() {
  /// A store that hears only what the test says.
  void withStore(void Function(HandBackend backend, Store store) body) {
    final backend = HandBackend();
    final container = ProviderContainer(
      overrides: [backendProvider.overrideWithValue(backend)],
    );
    body(backend, container.read(storeProvider.notifier));
    container.dispose();
  }

  /// What the fake back end decides in [script], in its order.
  Future<List<DecisionItem>> decisionsOf(
    WidgetTester tester,
    Script script,
  ) async {
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(tester.binding.clock.now)],
    );
    container
      ..read(scriptProvider.notifier).play(script)
      ..listen(storeProvider, (_, _) {})
      ..listen(scriptedPersonProvider, (_, _) {});
    final backend = container.read(backendProvider) as FakeBackend;
    final store = container.read(storeProvider.notifier);
    final decisions = <DecisionItem>[];
    final sub = backend.messages.listen((message) {
      if (message is DecisionItem) decisions.add(message);
    });
    for (var i = 0; i < 2400 && !backend.finished.value; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      store
        ..answerCall().ignore()
        ..acceptNotice().ignore();
    }
    await tester.pump(const Duration(seconds: 15));
    sub.cancel().ignore();
    container.dispose();
    await tester.pump(const Duration(seconds: 5));
    return decisions;
  }

  String known(StoreData data) => [
    for (final id in data.chats.keys.toList()..sort())
      if (data.chats[id] case final chat?) ...[
        '$id ${chat.current?.decisionSeq} ${chat.level.name}',
        for (final event in chat.facts.keys.toList()..sort())
          '  $event ${chat.facts[event]!.decisionSeq}',
      ],
  ].join('\n');

  for (final script in Script.values) {
    testWidgets('${script.label}: in any order the end is the same', (
      tester,
    ) async {
      final decisions = await decisionsOf(tester, script);
      if (script == Script.bankScamChat || script == Script.bankScamCall) {
        expect(decisions.length, greaterThan(4));
      }
      late String inOrder;
      withStore((backend, store) {
        decisions.forEach(backend.say);
        inOrder = known(store.state);
        for (final item in decisions) {
          final chat = store.state.chats[item.decision.conversationId]!;
          final last = decisions.lastWhere(
            (other) =>
                other.decision.conversationId == item.decision.conversationId,
          );
          expect(chat.level, last.decision.level);
        }
      });
      for (var seed = 0; seed < 20; seed++) {
        withStore((backend, store) {
          // Some come twice, as after a lost connection.
          final random = Random(seed);
          [
              ...decisions,
              for (final item in decisions)
                if (random.nextBool())
                  DecisionItem(
                    itemId: '${item.itemId} again',
                    decision: item.decision,
                  ),
            ]
            ..shuffle(random)
            ..forEach(backend.say);
          expect(known(store.state), inOrder, reason: 'seed $seed');
        });
      }
    });

    testWidgets('${script.label}: hiding never lowers the level', (
      tester,
    ) async {
      final decisions = await decisionsOf(tester, script);
      withStore((backend, store) {
        for (final item in decisions) {
          final decision = item.decision;
          final id = decision.conversationId;
          final before = store.state.chats[id];
          backend.say(item);
          var chat = store.state.chats[id]!;
          if (decision.level.index > (before?.level ?? Level.safe).index) {
            expect(chat.hidden, isFalse, reason: 'a stronger one shows itself');
          }
          store.hideWarning(id);
          chat = store.state.chats[id]!;
          expect(chat.level, decision.level);
          expect(chat.current, decision);
          expect(chat.warned, decision.level.index >= Level.warn.index);
        }
      });
    });
  }

  group('in a call', () {
    CurrentCallView view(Store store) => (
      level: store.state.call!.warning?.level,
      hidden: store.state.call!.hidden,
      seq: store.state.call!.warning?.decisionSeq,
    );

    void inCall(void Function(HandBackend backend, Store store) body) =>
        withStore((backend, store) async {
          backend.say(
            const CallUpdate(
              callId: 'call',
              conversationId: 'c',
              state: CallState.ringing,
              checked: true,
              endReason: null,
            ),
          );
          body(backend, store);
        });

    test('a stronger warning takes the place of a weaker one', () {
      inCall((backend, store) {
        backend.say(decision(1, Level.caution));
        expect(view(store).level, isNull, reason: 'a caution shows no card');
        backend.say(decision(2, Level.warn));
        store.hideCallWarning();
        expect(view(store), (level: Level.warn, hidden: true, seq: 2));
        backend.say(decision(3, Level.helpNow));
        expect(view(store), (level: Level.helpNow, hidden: false, seq: 3));
      });
    });

    test('a late decision never replaces a newer one', () {
      inCall((backend, store) {
        backend
          ..say(decision(5, Level.warn))
          ..say(decision(4, Level.helpNow))
          ..say(decision(5, Level.warn));
        expect(view(store), (level: Level.warn, hidden: false, seq: 5));
      });
    });

    test('a hidden warning opens when the same request comes back', () {
      inCall((backend, store) {
        backend.say(decision(1, Level.warn));
        store
          ..hideCallWarning()
          ..hideWarning('c');
        backend.say(decision(2, Level.warn, event: 'e2'));
        expect(view(store).hidden, isTrue, reason: 'nothing new');
        backend.say(decision(3, Level.safe, event: 'e3'));
        expect(view(store).level, Level.warn, reason: 'until the call ends');
        backend.say(decision(4, Level.warn, event: 'e4'));
        expect(view(store).hidden, isFalse);
        expect(store.state.chats['c']!.hidden, isFalse);
      });
    });
  });
}

typedef CurrentCallView = ({Level? level, bool hidden, int? seq});
