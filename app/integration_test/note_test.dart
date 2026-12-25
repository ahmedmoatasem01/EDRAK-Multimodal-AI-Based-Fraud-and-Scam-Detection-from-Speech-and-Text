import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:edrak/app.dart';
import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/design/widgets/chat_box.dart';
import 'package:edrak/design/widgets/voice_bubble.dart';
import 'package:edrak/features/chat/note_player.dart';
import 'package:edrak/features/chat/note_recorder.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'mailbox.dart';
import 'second_phone.dart';

/// Task 5.6: a voice note through the real server, with the real microphone and speaker of this phone. README, "The app
/// with the real server". The microphone must be allowed before it starts.
const _invites = String.fromEnvironment('EDRAK_TEST_INVITES');

/// How long the notes are, one after the other. 300 records until the app stops by itself, which is the longest note.
const _lengths = String.fromEnvironment(
  'EDRAK_TEST_SECONDS',
  defaultValue: '5',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a voice note goes both ways', (tester) async {
    expect(Config.fakeBackend, isFalse, reason: 'config/server.json');
    final invites = _invites.split(',');
    expect(invites, hasLength(2), reason: 'two invites are needed');
    final one = const Uuid().v4().substring(0, 8);

    Future<void> until(bool Function() what, {int seconds = 20}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (!what() && DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(what(), isTrue);
    }

    Future<void> tap(Finder what) async {
      await until(() => what.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.ensureVisible(what.first);
      await tester.tap(what.first);
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> join(Backend backend, String name, String invite) async {
      final email = '${name.toLowerCase()}.$one@mail.example';
      await backend.startEmail(email);
      await backend.verifyEmail(
        email: email,
        code: await codeFor(email),
        invite: invite,
      );
      await backend.consent('1');
      await backend.changeName(name);
    }

    final clean = ProviderContainer();
    await clean.read(onPhoneProvider).clear();
    await clean.read(phoneFilesProvider).erase();
    clean.dispose();

    // Nour is on this phone, with its pages. Mona has only the connection.
    final app = ProviderContainer();
    await app.read(phoneFilesProvider).prepare();
    final phone = app.read(onPhoneProvider);
    await phone.write('joined', '1');
    await join(app.read(backendProvider), 'Nour', invites[0]);
    final mona = secondPhone();
    await join(mona, 'Mona', invites[1]);
    final nour = await mona.findPerson('nour.$one@mail.example');
    final chat = await mona.openConversation(nour.accountId);
    final got = <MessageItem>[];
    mona.messages.listen((one) {
      if (one is! MessageItem) return;
      got.add(one);
      mona.send(Ack(itemIds: [one.itemId]));
    });
    mona.start();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: EdrakApp(start: await firstPage(phone)),
      ),
    );
    await until(() => mona.online.value);
    mona.send(
      SendMessage(
        clientId: const Uuid().v4(),
        conversationId: chat.conversationId,
        text: 'Say something',
      ),
    );
    await tap(find.textContaining('Say something'));

    final folder = await getTemporaryDirectory();
    NotePlay play() => app.read(notePlayerProvider);
    final playButton = find.bySemanticsLabel(Texts.playVoiceNote);
    final pauseButton = find.bySemanticsLabel(Texts.pauseVoiceNote);

    for (final seconds in _lengths.split(',').map(int.parse)) {
      // Nour records, listens, and sends it.
      await tap(find.bySemanticsLabel(Texts.recordVoiceNote));
      await until(() => app.read(noteRecorderProvider) != null);
      if (seconds < 300) {
        await until(
          () => app.read(noteRecorderProvider)!.seconds >= seconds,
          seconds: seconds + 10,
        );
        await tap(find.bySemanticsLabel(Texts.stop));
      }
      await until(
        () => !app.read(noteRecorderProvider)!.recording,
        seconds: seconds + 20,
      );
      final length = app.read(noteRecorderProvider)!.seconds;
      await tap(
        find.descendant(of: find.byType(EdrakRecordBox), matching: playButton),
      );
      await until(() => play().at > const Duration(seconds: 2));
      await tap(pauseButton);
      final paused = play().at;
      await tester.pump(const Duration(seconds: 1));
      expect((play().playing, play().at), (false, paused));
      await tap(find.bySemanticsLabel(Texts.send));

      // Mona gets it.
      await until(() => got.isNotEmpty, seconds: 60);
      final note = got.removeAt(0).note!;
      expect(note.durationS, length);
      final sound = await mona.noteAudio(note.noteId);
      final file = File('${folder.path}/check.m4a')..writeAsBytesSync(sound);
      final player = AudioPlayer();
      final real = await player.setFilePath(file.path);
      await player.dispose();
      file.deleteSync();
      // ignore: avoid_print
      print(
        'NOTE says ${length.toStringAsFixed(1)} s, '
        'plays ${(real!.inMilliseconds / 1000).toStringAsFixed(1)} s, '
        'has ${sound.length} bytes',
      );
      expect(real.inMilliseconds / 1000, closeTo(length, 1));
      // After "I have it" the server has it no more.
      await mona.noteReceived(note.noteId);
      await expectLater(
        mona.noteAudio(note.noteId),
        throwsA(isA<BackendException>()),
      );

      // Mona sends the same sound back. It is fetched without a tap, and then it plays.
      final before = find.byType(EdrakVoiceBubble).evaluate().length;
      final sent = await mona.sendNote(
        NewNote(
          clientId: const Uuid().v4(),
          conversationId: chat.conversationId,
          durationS: length,
          sha256: '${sha256.convert(sound)}',
        ),
        sound,
      );
      await until(
        () => find.byType(EdrakVoiceBubble).evaluate().length > before,
      );
      await tester.pump(const Duration(seconds: 1));
      Future<Uint8List?> kept() async {
        final database = app.read(phoneFilesProvider).nowOpen;
        return database?.sound(sent.noteId);
      }

      for (var i = 0; i < 100 && await kept() == null; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(await kept(), sound);
      await tap(
        find.descendant(
          of: find.byType(EdrakVoiceBubble).first,
          matching: playButton,
        ),
      );
      await until(() => play().at > const Duration(seconds: 2));
      expect(play().noteId, sent.noteId);
      if (seconds < 60) {
        // To its end, and then it stands still at the start.
        await until(() => play().noteId == null, seconds: seconds + 10);
        expect(play().problem, isNull);
      } else {
        await tap(pauseButton);
      }
      await tester.pump(const Duration(seconds: 1));
    }

    // Nothing lies open on the phone.
    final open = [
      for (final one in folder.listSync(recursive: true).whereType<File>())
        if (one.path.endsWith('.m4a')) one.path,
    ];
    expect(open, isEmpty);
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  }, timeout: const Timeout(Duration(minutes: 9)));
}
