import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'scripted_phone.dart';

/// A back end with everything it sent, on the fake clock of the widget tests.
class Play {
  Play(this.tester, Script script, {bool withPhone = true})
    : backend = FakeBackend(script, now: () => tester.binding.clock.now()) {
    backend.messages.listen((message) {
      seen.add((tester.binding.clock.now(), message));
    });
    if (withPhone) phone = ScriptedPhone(backend);
    backend.start();
  }

  final WidgetTester tester;
  final FakeBackend backend;
  ScriptedPhone? phone;
  final seen = <(DateTime, ServerMessage)>[];

  /// Every message once: after a break an item may come again, and a phone drops what it has.
  Iterable<T> all<T extends ServerMessage>() {
    final known = <String>{};
    return seen
        .map((entry) => entry.$2)
        .whereType<T>()
        .where((m) => m is! ServerItem || known.add(m.itemId))
        .toList();
  }

  Iterable<DecisionItem> decisionsOf(String golden) => all<DecisionItem>()
      .where((item) => item.decision.conversationId == idOf(golden));

  Future<void> wait([Duration time = const Duration(seconds: 1)]) async {
    for (var gone = Duration.zero; gone < time; gone += _step) {
      await tester.pump(_step);
    }
  }

  static const _step = Duration(milliseconds: 100);

  Future<void> until(bool Function() reached, {int seconds = 240}) async {
    for (var i = 0; i < seconds * 10 && !reached(); i++) {
      await tester.pump(_step);
    }
    expect(reached(), isTrue, reason: 'not reached in $seconds seconds');
  }

  Future<void> toTheEnd() => until(() => backend.finished.value);

  /// Waits for a request on the fake clock.
  Future<T> ask<T>(Future<T> request) async {
    T? answer;
    Object? error;
    var done = false;
    request
        .then((value) => answer = value)
        .catchError((Object e) {
          error = e;
          return answer as T;
        })
        .whenComplete(() => done = true)
        .ignore();
    await until(() => done, seconds: 10);
    if (error != null) throw error!;
    return answer as T;
  }

  /// The error of a request that must fail.
  Future<Object> refusal(Future<Object?> request) async {
    try {
      await ask(request);
    } on Exception catch (error) {
      return error;
    }
    fail('the request was not refused');
  }

  /// Not awaited: closing a stream needs the fake clock, and that only moves with a pump.
  Future<void> close() async {
    phone?.close().ignore();
    backend.close().ignore();
    await tester.pump();
  }
}

String idOf(String golden) => GoldenConversation(golden).id;

Matcher refusedWith(String code) =>
    isA<BackendException>().having((e) => e.code, 'code', code);

void main() {
  void play(
    String name,
    Script script,
    Future<void> Function(Play play) body, {
    bool withPhone = true,
  }) => testWidgets(name, (tester) async {
    final play = Play(tester, script, withPhone: withPhone);
    await body(play);
    await play.close();
  });

  group('every script plays to its end', () {
    /// The level the rules give at the end of each golden conversation.
    const ends = {
      Script.normalChat: Level.safe,
      Script.bankScamChat: Level.warn,
      Script.bankScamCall: Level.warn,
      Script.friendMoney: Level.helpNow,
      Script.lookAlikeLink: Level.helpNow,
      Script.arabic: Level.warn,
      Script.offline: Level.safe,
      Script.slow: Level.warn,
      Script.notChecking: Level.helpNow,
    };

    for (final script in Script.values) {
      play(script.label, script, (play) async {
        await play.toTheEnd();
        await play.wait(const Duration(seconds: 2));
        if (script == Script.empty) {
          expect(play.all<ServerItem>(), isEmpty);
          expect(await play.ask(play.backend.contacts()), isEmpty);
          expect(await play.ask(play.backend.conversations()), isEmpty);
          return;
        }
        final golden = GoldenConversation(script.conversations.first);
        final decisions = play
            .decisionsOf(script.conversations.first)
            .map((item) => item.decision)
            .toList();
        expect(decisions, hasLength(golden.steps.length));
        expect(decisions.last.level, ends[script]);
        expect(
          decisions.map((decision) => decision.decisionSeq),
          List.generate(decisions.length, (i) => i + 1),
        );
        final theirs = golden.steps.where(
          (step) =>
              !step.mine && !step.late && !step.channel.startsWith('call'),
        );
        expect(
          play
              .all<MessageItem>()
              .where((item) => item.conversationId == golden.id)
              .map((item) => item.eventId),
          theirs.map((step) => step.eventId),
        );
        final mine = golden.steps.where(
          (step) => step.mine && step.channel == 'chat',
        );
        expect(
          play.all<Accepted>().map((accepted) => accepted.eventId),
          mine.map((step) => step.eventId),
        );
      });
    }
  });

  group('the special scripts', () {
    play(
      'bank scam in a call: rings, warns once with a full screen, ends',
      (Script.bankScamCall),
      (play) async {
        await play.toTheEnd();
        final updates = play.all<CallUpdate>().toList();
        expect(updates.map((update) => update.state), CallState.values);
        expect(updates.map((update) => update.checked), [
          false,
          false,
          false,
          true,
          false,
        ]);
        expect(updates.last.endReason, EndReason.hungUp);
        final full = play
            .decisionsOf('G02')
            .where((item) => item.decision.ui.fullScreen);
        expect(full, isNotEmpty);
        expect(full.first.decision.level, Level.warn);
        final item = play.all<CallItem>().single;
        expect(item.warned, isTrue);
        expect(item.durationS, inInclusiveRange(40, 60));
      },
    );

    play('offline: nothing is lost', Script.offline, (play) async {
      final states = <bool>[];
      play.backend.online.addListener(
        () => states.add(play.backend.online.value),
      );
      await play.until(() => states.length == 2);
      expect(play.backend.send(const Ping()), isFalse, reason: 'no connection');
      expect(
        await play.refusal(play.backend.contacts()),
        isA<OfflineException>(),
      );
      await play.toTheEnd();
      expect(states, [true, false, true, false, true]);
      // Each message has one place in the chat, without a gap.
      final places = [
        for (final m in play.all<MessageItem>())
          if (m.conversationId == idOf('G04')) m.seq,
        for (final m in play.all<Accepted>()) m.seq,
      ]..sort();
      expect(places, [1, 2, 3, 4]);
    });

    play('slow: the decision comes seconds after the message', Script.slow, (
      play,
    ) async {
      await play.toTheEnd();
      DateTime when(bool Function(ServerMessage) wanted) =>
          play.seen.firstWhere((entry) => wanted(entry.$2)).$1;
      final link = GoldenConversation('G26').steps.first.eventId;
      final message = when((m) => m is MessageItem && m.eventId == link);
      final decision = when(
        (m) => m is DecisionItem && m.decision.eventId == link,
      );
      expect(decision.difference(message).inSeconds, greaterThanOrEqualTo(5));
      // The late facts about the link raise the level: a new revision of the same card.
      final [first, second, _] = play.decisionsOf('G26').toList();
      expect(first.decision.level, Level.safe);
      expect(second.decision.level, Level.warn);
      expect(second.decision.cardId, first.decision.cardId);
      expect(second.decision.revision, 1);
    });

    play('a part not checking says so everywhere', Script.notChecking, (
      play,
    ) async {
      final config = await play.ask(play.backend.config());
      expect(config.parts.voiceNotes, PartState.off);
      expect(config.parts.calls, PartState.off);
      await play.toTheEnd();
      final note = play.all<MessageItem>().singleWhere((m) => m.note != null);
      final about = play
          .decisionsOf('G15')
          .singleWhere((item) => item.decision.eventId == note.eventId);
      expect(about.decision.checked, isFalse);
      expect(about.decision.noteId, note.note!.noteId);
      expect(play.all<PartsChanged>().map((change) => change.parts.chats), [
        PartState.off,
        PartState.on,
      ]);
      // The call is never shown as checked, and nothing is decided about it.
      expect(play.all<CallUpdate>().last.state, CallState.ended);
      expect(play.all<CallUpdate>().any((update) => update.checked), isFalse);
      expect(play.decisionsOf('G10'), isEmpty);
    });

    play('Arabic: a caution that says it was not checked', Script.arabic, (
      play,
    ) async {
      await play.toTheEnd();
      final first = play.decisionsOf('G07').first.decision;
      expect(first.checked, isFalse);
      expect(first.level, Level.caution);
    });
  });

  group('the person does something else', () {
    play(
      '"I already did it" gives Help now, and it stays',
      (Script.bankScamChat),
      (play) async {
        await play.until(
          () => play
              .decisionsOf('G01')
              .any((item) => item.decision.level == Level.warn),
        );
        final warning = play.decisionsOf('G01').last.decision;
        play.backend.send(
          SendFeedback(
            clientId: 'f1',
            cardId: warning.cardId,
            revision: warning.revision,
            slotId: warning.slots.first.slotId,
            kind: FeedbackKind.alreadyDidIt,
            at: DateTime.utc(2026),
          ),
        );
        await play.wait();
        expect(play.all<FeedbackSaved>().single.clientId, 'f1');
        final help = play.decisionsOf('G01').last.decision;
        expect(help.level, Level.helpNow);
        expect(help.help!.items.first.objectType, ObjectType.otp);
        expect(help.checked, isNull, reason: 'made by feedback');
        expect(help.revision, warning.revision + 1);
        await play.toTheEnd();
        expect(play.decisionsOf('G01').last.decision.level, Level.helpNow);
      },
    );

    play(
      'a false alarm is saved and does not change the level',
      (Script.bankScamChat),
      (play) async {
        await play.toTheEnd();
        final before = play.decisionsOf('G01').length;
        play.backend.send(
          SendFeedback(
            clientId: 'f2',
            cardId: play.decisionsOf('G01').last.decision.cardId,
            revision: 0,
            slotId: null,
            kind: FeedbackKind.markFalseAlarm,
            at: DateTime.utc(2026),
          ),
        );
        await play.wait();
        expect(play.all<FeedbackSaved>(), hasLength(1));
        expect(play.decisionsOf('G01'), hasLength(before));
      },
    );

    play(
      'after a block nothing more comes, and the script still ends',
      (Script.bankScamChat),
      (play) async {
        await play.until(
          () => play.all<MessageItem>().any(
            (item) => item.conversationId == idOf('G01'),
          ),
        );
        final person = GoldenConversation('G01').person.accountId;
        await play.ask(play.backend.block(person));
        final before = play.all<MessageItem>().length;
        await play.toTheEnd();
        expect(play.all<MessageItem>(), hasLength(before));
        final contacts = await play.ask(play.backend.contacts());
        expect(
          contacts.singleWhere((c) => c.accountId == person).blocked,
          isTrue,
        );
      },
    );

    play(
      'my own words get through and leave the level as it is',
      (Script.lookAlikeLink),
      (play) async {
        await play.toTheEnd();
        final message = SendMessage(
          clientId: 'm1',
          conversationId: idOf('G06'),
          text: 'Who is this?',
        );
        play.backend.send(message);
        play.backend.send(message);
        await play.wait(const Duration(seconds: 3));
        final accepted = play.all<Accepted>().where((a) => a.clientId == 'm1');
        expect(accepted.map((a) => a.eventId).toSet(), hasLength(1));
        final last = play.decisionsOf('G06').last.decision;
        expect(last.eventId, accepted.first.eventId);
        expect(last.level, Level.helpNow);
        expect(last.ui.sound, isFalse);
        expect(play.all<ChatStatus>().last.readUpTo, accepted.first.seq);
      },
    );

    play(
      'a message that is too long or goes nowhere is refused',
      (Script.normalChat),
      (play) async {
        await play.toTheEnd();
        for (final (id, chat, text) in [
          ('a', idOf('G05'), 'x' * 4001),
          ('b', 'nowhere', 'Hello'),
        ]) {
          play.backend.send(
            SendMessage(clientId: id, conversationId: chat, text: text),
          );
        }
        await play.wait();
        expect(play.all<Rejected>().map((r) => r.code), [
          RejectCode.tooLong,
          RejectCode.notYourChat,
        ]);
      },
    );

    play('items without an ack come again after a break', Script.offline, (
      play,
    ) async {
      await play.until(() => play.all<Ready>().length == 2);
      await play.wait();
      final times = <String, int>{};
      for (final item in play.seen.map((e) => e.$2).whereType<ServerItem>()) {
        times[item.itemId] = (times[item.itemId] ?? 0) + 1;
      }
      expect(times.values, everyElement(2));
    }, withPhone: false);
  });

  group('calls', () {
    Future<CallUpdate> ringing(Play play) async {
      await play.until(() => play.all<CallUpdate>().isNotEmpty);
      return play.all<CallUpdate>().single;
    }

    play('nobody answers: missed after 45 seconds', Script.bankScamCall, (
      play,
    ) async {
      await ringing(play);
      await play.wait(const Duration(seconds: 46));
      expect(play.all<CallItem>().single.endReason, EndReason.missed);
      expect(play.all<CallItem>().single.durationS, 0);
      await play.toTheEnd();
      expect(play.all<CallUpdate>(), hasLength(2));
    }, withPhone: false);

    play('declined, and the notice declined', Script.bankScamCall, (
      play,
    ) async {
      final call = await ringing(play);
      await play.ask(play.backend.declineCall(call.callId));
      await play.wait();
      expect(play.all<CallItem>().single.endReason, EndReason.declined);
      expect(
        await play.refusal(play.backend.answerCall(call.callId)),
        refusedWith('not_now'),
      );
    }, withPhone: false);

    play('saying no to the notice ends the call', Script.bankScamCall, (
      play,
    ) async {
      final call = await ringing(play);
      await play.ask(play.backend.answerCall(call.callId));
      await play.ask(play.backend.acceptNotice(call.callId, accept: false));
      await play.wait();
      expect(play.all<CallItem>().single.endReason, EndReason.noticeDeclined);
    }, withPhone: false);

    play(
      'I hang up early: the script goes on without the rest',
      (Script.bankScamCall),
      (play) async {
        await play.until(
          () =>
              play.all<CallUpdate>().any((u) => u.state == CallState.connected),
        );
        await play.ask(
          play.backend.endCall(play.all<CallUpdate>().last.callId),
        );
        await play.toTheEnd();
        expect(play.all<CallItem>().single.warned, isFalse);
        expect(play.all<MessageItem>().last.conversationId, idOf('G02'));
      },
    );

    play('I call somebody', Script.normalChat, (play) async {
      await play.toTheEnd();
      final request = NewCall(
        clientId: 'c1',
        conversationId: idOf('G05'),
        noticeOk: true,
      );
      final started = await play.ask(play.backend.startCall(request));
      final again = await play.ask(play.backend.startCall(request));
      expect(again.callId, started.callId);
      await play.until(
        () => play.all<CallUpdate>().last.state == CallState.connecting,
      );
      await play.ask(play.backend.joinCall(started.callId));
      await play.wait(const Duration(seconds: 10));
      expect(play.all<CallUpdate>().last.checked, isTrue);
      await play.ask(play.backend.endCall(started.callId));
      final info = await play.ask(play.backend.callInfo(started.callId));
      expect(info.endReason, EndReason.hungUp);
    }, withPhone: true);
  });

  group('requests', () {
    play(
      'sign-in: wrong and old codes, and the invite of a new account',
      (Script.empty),
      (play) async {
        Future<bool> verify(String email, String code, [String? invite]) =>
            play.backend.verifyEmail(email: email, code: code, invite: invite);
        expect(await play.ask(verify('nour@mail.example', '123456')), isFalse);
        expect(
          await play.refusal(verify('a@b.example', '000000')),
          refusedWith('code_wrong'),
        );
        expect(
          await play.refusal(verify('a@b.example', '111111')),
          refusedWith('code_expired'),
        );
        expect(
          await play.refusal(verify('new@b.example', '123456')),
          refusedWith('invite_needed'),
        );
        expect(
          await play.refusal(verify('new@b.example', '123456', 'wrong')),
          refusedWith('invite_wrong'),
        );
        expect(await play.ask(verify('new@b.example', '123456', 'ok')), isTrue);
      },
    );

    play('people: find, save, rename, remove, open a chat', Script.empty, (
      play,
    ) async {
      final backend = play.backend;
      expect(
        await play.refusal(backend.findPerson('nobody@mail.example')),
        refusedWith('not_found'),
      );
      final mona = await play.ask(backend.findPerson(' Mona@mail.example '));
      expect(mona.displayName, 'Mona');
      expect(await play.ask(backend.contacts()), isEmpty);
      final id = mona.accountId;
      await play.ask(
        backend.saveContact(NewContact(accountId: id, savedName: 'Mona')),
      );
      final renamed = await play.ask(backend.renameContact(id, 'Mona H.'));
      expect(renamed.savedName, 'Mona H.');
      expect(await play.ask(backend.contacts()), hasLength(1));
      final chat = await play.ask(backend.openConversation(id));
      expect(chat.accountId, id);
      expect((await play.ask(backend.removeContact(id))).savedName, isNull);
      expect(await play.ask(backend.protection(chat.conversationId)), isNull);
    });

    play(
      'a voice note comes with sound of the right length',
      (Script.notChecking),
      (play) async {
        await play.until(
          () => play.all<MessageItem>().any((m) => m.note != null),
        );
        final note = play
            .all<MessageItem>()
            .firstWhere((m) => m.note != null)
            .note!;
        final audio = await play.ask(play.backend.noteAudio(note.noteId));
        expect(String.fromCharCodes(audio.take(4)), 'RIFF');
        expect((audio.length - 44) / 8000, note.durationS);
        await play.ask(play.backend.noteReceived(note.noteId));
      },
    );

    play('my own voice note, sent twice, is one note', Script.normalChat, (
      play,
    ) async {
      await play.toTheEnd();
      final note = NewNote(
        clientId: 'n1',
        conversationId: idOf('G05'),
        durationS: 3,
        sha256: '0' * 64,
      );
      final first = await play.ask(play.backend.sendNote(note, Uint8List(1)));
      final second = await play.ask(play.backend.sendNote(note, Uint8List(1)));
      expect(second.noteId, first.noteId);
    });

    play('me: name, consent, delete', Script.empty, (play) async {
      // Somebody who is known has agreed before, a new account has not.
      expect((await play.ask(play.backend.profile())).consentVersion, '1');
      await play.ask(
        play.backend.verifyEmail(
          email: 'new@mail.example',
          code: '123456',
          invite: 'friend',
        ),
      );
      final me = await play.ask(play.backend.profile());
      expect((me.consentVersion, me.displayName), (null, ''));
      expect(
        (await play.ask(play.backend.consent('2026-12'))).consentVersion,
        '2026-12',
      );
      expect(
        (await play.ask(play.backend.changeName('N. H.'))).displayName,
        'N. H.',
      );
      await play.ask(play.backend.deleteAccount());
      await play.wait();
      expect(play.all<SignedOut>().single.why, SignedOutWhy.deleted);
    });
  });
}
