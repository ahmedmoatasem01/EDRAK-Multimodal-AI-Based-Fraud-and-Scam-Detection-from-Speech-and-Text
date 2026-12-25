import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/widgets/chat_box.dart';
import 'package:edrak/design/widgets/voice_bubble.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/chat/note_player.dart';
import 'package:edrak/features/chat/note_recorder.dart';
import 'package:edrak/platform/note_microphone.dart';
import 'package:edrak/platform/note_speaker.dart';
import 'package:edrak/platform/phone_access.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test_phone.dart';
import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

class _Microphone implements NoteMicrophone {
  _Microphone({this.works = true});

  final bool works;
  bool hears = true;
  final did = <String>[];

  @override
  bool listens = false;

  @override
  Future<bool> start() async {
    did.add('start');
    return works;
  }

  @override
  Future<Uint8List?> stop() async {
    did.add('stop');
    return !hears ? null : Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<void> cancel() async => did.add('cancel');
}

class _Speaker implements NoteSpeaker {
  final did = <String>[];
  bool plays = true;
  late void Function(Duration at) at;
  late void Function() end;

  @override
  Future<bool> start(
    Uint8List sound, {
    required Duration from,
    required void Function(Duration at) at,
    required void Function() end,
  }) async {
    did.add('start ${from.inSeconds}');
    this
      ..at = at
      ..end = end;
    return plays;
  }

  @override
  Future<void> stop() async {
    if (did.isNotEmpty && did.last != 'stop') did.add('stop');
  }
}

void main() {
  final id = idOf(Script.normalChat);

  /// A quiet chat with nothing left to come.
  Future<(OpenApp, _Microphone)> quiet(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
    TestPhone? phone,
    bool works = true,
  }) async {
    final microphone = _Microphone(works: works);
    final app = await openChat(
      tester,
      Script.normalChat,
      size: size,
      text: text,
      access: phone ?? TestPhone(),
      microphone: microphone,
    );
    await app.toTheEnd();
    return (app, microphone);
  }

  NoteDraft? draftOf(OpenApp app) => app.container.read(noteRecorderProvider);

  for (final (size, text) in sizes) {
    testWidgets('record, cancel, listen, send at $size, text $text', (
      tester,
    ) async {
      final phone = TestPhone();
      final (app, microphone) = await quiet(
        tester,
        size: size,
        text: text,
        phone: phone,
      );
      Chat chat() => app.data.chats[id]!;
      final before = chat().lines.length;

      await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
      expect(phone.did, ['ask microphone']);
      expect(find.bySemanticsLabel(Texts.recording), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.cancel));
      expect(find.byType(EdrakChatBox), findsOneWidget);
      expect(microphone.did, ['start', 'cancel']);

      await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
      await app.wait(const Duration(seconds: 6));
      expect(find.text('0:07'), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.stop));
      expect(draftOf(app)!.recording, isFalse);
      final play = find.descendant(
        of: find.byType(EdrakRecordBox),
        matching: find.bySemanticsLabel(Texts.playVoiceNote),
      );
      await app.tap(play);
      await app.wait();
      expect(find.text('0:05'), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.pauseVoiceNote));
      expect(play, findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.send));
      expect(find.byType(EdrakRecordBox), findsNothing);
      expect(chat().lines, hasLength(before + 1));
      await app.wait(const Duration(seconds: 3));
      final line = chat().last!;
      expect(line.state, LineState.sent);
      expect(line.note!.durationS, closeTo(7, .3));
      expect(line.seq! <= chat().readUpTo, isTrue);
      expect(chat().checkOf(line), CheckState.checked);

      // My own note plays again without a connection.
      app.backend.breakFor(const Duration(seconds: 20));
      await app.tap(
        find.descendant(
          of: find.byType(EdrakVoiceBubble).last,
          matching: find.bySemanticsLabel(Texts.playVoiceNote),
        ),
      );
      expect(find.bySemanticsLabel(Texts.pauseVoiceNote), findsOneWidget);
      await app.wait(const Duration(seconds: 20));
      await app.close();
    });
  }

  testWidgets('sent while it records', (tester) async {
    final (app, microphone) = await quiet(tester);
    await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
    await app.wait(const Duration(seconds: 2));
    await app.tap(find.bySemanticsLabel(Texts.send));
    expect(microphone.did, ['start', 'stop']);
    expect(app.data.chats[id]!.last!.note, isNotNull);
    await app.wait(const Duration(seconds: 3));
    await app.close();
  });

  testWidgets('it ends by itself after 5 minutes and is not sent', (
    tester,
  ) async {
    final (app, _) = await quiet(tester);
    final before = app.data.chats[id]!.lines.length;
    await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
    await app.wait(const Duration(seconds: 301));
    expect(draftOf(app)!.recording, isFalse);
    expect(find.text('5:00'), findsOneWidget);
    expect(app.data.chats[id]!.lines, hasLength(before));
    await app.close();
  });

  testWidgets('a refused microphone says what does not work', (tester) async {
    final phone = TestPhone(answer: AccessState.refused);
    final (app, microphone) = await quiet(tester, phone: phone);
    await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
    expect(find.text(Texts.noMicrophone), findsOneWidget);
    expect(microphone.did, isEmpty);
    await app.tap(find.text(Texts.settings));
    expect(phone.did.last, 'settings microphone');
    expect(find.text(Texts.noMicrophone), findsNothing);
    await app.close();
  });

  testWidgets('a microphone that is busy starts nothing', (tester) async {
    final (app, _) = await quiet(tester, works: false);
    await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
    expect(find.byType(EdrakRecordBox), findsNothing);
    await app.close();
  });

  testWidgets('a call ends the recording, and nothing records during it', (
    tester,
  ) async {
    final (app, microphone) = await quiet(tester);
    await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
    await app.wait(const Duration(seconds: 2));
    await app.tap(find.bySemanticsLabel(Texts.call));
    expect(microphone.did, ['start', 'stop']);
    await app.acceptNotice();
    await app.until(() => app.data.call!.state == CallState.connected);
    await app.wait();
    await app.tap(find.bySemanticsLabel(Texts.backToChat));
    // What was said so far is still there. It cannot be heard now, but sent.
    final box = tester.widget<EdrakRecordBox>(find.byType(EdrakRecordBox));
    expect(box.recording, isFalse);
    expect(box.onPlay, isNull);
    await app.tap(find.bySemanticsLabel(Texts.send));
    expect(
      tester.widget<EdrakChatBox>(find.byType(EdrakChatBox)).onRecord,
      isNull,
    );
    app.container.read(storeProvider.notifier).endCall();
    await app.callIsOver();
    await app.close();
  });

  testWidgets('leaving the chat forgets the recording', (tester) async {
    final (app, microphone) = await quiet(tester);
    await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
    await app.tap(find.bySemanticsLabel(Texts.back));
    expect(find.byType(ChatScreen), findsNothing);
    expect(microphone.did, ['start', 'cancel']);
    expect(draftOf(app), isNull);
    await app.close();
  });

  testWidgets('in the background it stops and stays', (tester) async {
    final (app, microphone) = await quiet(tester);
    await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
    await app.wait();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await app.wait();
    expect(microphone.did, ['start', 'stop']);
    expect(draftOf(app)!.recording, isFalse);
    await app.close();
  });

  testWidgets('without a connection a note waits, and then goes out', (
    tester,
  ) async {
    final (app, _) = await quiet(tester);
    app.backend.breakFor(const Duration(seconds: 10));
    await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
    await app.wait(const Duration(seconds: 2));
    await app.tap(find.bySemanticsLabel(Texts.send));
    expect(app.data.chats[id]!.last!.state, LineState.sending);
    await app.until(() => app.data.online);
    await app.wait(const Duration(seconds: 2));
    expect(app.data.chats[id]!.last!.state, LineState.sent);
    await app.close();
  });

  testWidgets('the page follows the sound', (tester) async {
    final speaker = _Speaker();
    final app = await openChat(tester, Script.notChecking, speaker: speaker);
    await app.until(() => find.byType(EdrakVoiceBubble).evaluate().isNotEmpty);
    NotePlay now() => app.container.read(notePlayerProvider);
    final play = find.bySemanticsLabel(Texts.playVoiceNote).first;
    final pause = find.bySemanticsLabel(Texts.pauseVoiceNote);

    await app.tap(play);
    await app.wait();
    expect(speaker.did, ['start 0']);
    speaker.at(const Duration(seconds: 2));
    await app.wait();
    expect(now().at, const Duration(seconds: 2));
    await app.tap(pause);
    expect(speaker.did, ['start 0', 'stop']);
    // The last word of the sound that was stopped.
    speaker.at(const Duration(seconds: 9));
    expect((now().playing, now().at), (false, const Duration(seconds: 2)));
    await app.tap(play);
    await app.wait();
    expect(speaker.did.last, 'start 2');
    speaker.end();
    await app.wait();
    expect((now().playing, now().noteId, now().problem), (false, null, null));

    speaker.plays = false;
    await app.tap(play);
    await app.wait();
    expect((now().playing, now().problem), (false, NoteProblem.other));
    expect(find.text(Texts.wentWrong), findsOneWidget);
    await app.close();
  });

  testWidgets('signing out while it records switches the microphone off', (
    tester,
  ) async {
    final (app, microphone) = await quiet(tester);
    await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
    app.container.read(accountHereProvider.notifier).change(here: false);
    await app.wait();
    expect(microphone.did, ['start', 'cancel']);
    expect(draftOf(app), isNull);
    await app.close();
  });

  testWidgets('a microphone that heard nothing leaves no note', (tester) async {
    final (app, microphone) = await quiet(tester);
    microphone.hears = false;
    await app.tap(find.bySemanticsLabel(Texts.recordVoiceNote));
    await app.wait(const Duration(seconds: 2));
    final before = app.data.chats[id]!.lines.length;
    await app.tap(find.bySemanticsLabel(Texts.send));
    expect(app.data.chats[id]!.lines, hasLength(before));
    expect(draftOf(app), isNull);
    await app.close();
  });
}
