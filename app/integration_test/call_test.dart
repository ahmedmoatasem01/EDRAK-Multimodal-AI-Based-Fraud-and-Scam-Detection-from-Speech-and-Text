import 'dart:math';

import 'package:edrak/app.dart';
import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/current_call.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/platform/call_audio.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:uuid/uuid.dart';

import 'mailbox.dart';

/// How long each page stands still, so that a picture can be taken from outside.
const _still = Duration(
  seconds: int.fromEnvironment('EDRAK_TEST_PICTURE_SECONDS'),
);

/// Task 7.3: a call with real sound. The other person is `tools/call_test.py`, which also starts this app.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a call with real sound, both ways', (tester) async {
    expect(Config.fakeBackend, isFalse, reason: 'config/server.json');

    final [invite, seconds] = given;

    // ignore: avoid_print
    void say(String what) => print(what);

    Future<void> until(bool Function() what, [int seconds = 30]) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (!what() && DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(what(), isTrue);
    }

    Future<void> tap(Finder what) async {
      await until(() => what.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(what.first);
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> picture(String name) async {
      await tester.pump(const Duration(seconds: 1));
      say('PICTURE $name');
      await tester.pump(_still);
    }

    final app = ProviderContainer();
    await app.read(phoneFilesProvider).prepare();
    final phone = app.read(onPhoneProvider);
    await phone.write('joined', '1');
    final backend = app.read(backendProvider);
    final email = 'nour.${const Uuid().v4().substring(0, 8)}@mail.example';
    await backend.startEmail(email);
    await backend.verifyEmail(
      email: email,
      code: await codeFor(email),
      invite: invite,
    );
    await backend.consent('1');
    await backend.changeName('Nour');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: EdrakApp(start: await firstPage(phone)),
      ),
    );
    say('CALL account $email');

    CurrentCall? call() => app.read(storeProvider).call;
    final audio = app.read(callAudioProvider) as LiveKitCall;

    /// How loud the other person is here, from 0 to 1, over one second as the phone plays it.
    Future<double> hears() async {
      final other = audio.room!.remoteParticipants.values.single;
      final track = other.audioTrackPublications.single.track!;
      final before = await track.getReceiverStats();
      await tester.pump(const Duration(seconds: 1));
      final after = await track.getReceiverStats();
      final time = after!.totalSamplesDuration! - before!.totalSamplesDuration!;
      final energy = after.totalAudioEnergy! - before.totalAudioEnergy!;
      return time == 0 ? 0 : sqrt(energy / time);
    }

    // Nour calls. The other person has opened the chat already.
    final store = app.read(storeProvider.notifier);
    await until(() => app.read(storeProvider).chats.isNotEmpty, 60);
    final chat = app.read(storeProvider).chats.keys.single;
    store.startCall(chat);
    await until(() => find.byType(CallScreen).evaluate().isNotEmpty);
    await picture('call_notice');
    expect(find.text(Texts.noticeNotChecked), findsOneWidget);
    await tap(find.text(Texts.continueOn));
    await until(() => call()?.state == CallState.connected);
    final start = DateTime.now();
    await until(() => audio.room?.remoteParticipants.isNotEmpty ?? false);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(Texts.notChecked), findsOneWidget, reason: 'rule R10');
    final loud = await hears();
    say('CALL hears $loud');
    expect(loud, greaterThan(0.05));
    await picture('call_connected');

    await tap(find.bySemanticsLabel(Texts.mute));
    expect(audio.room!.localParticipant!.isMicrophoneEnabled(), isFalse);
    say('CALL muted');
    await tester.pump(const Duration(seconds: 3));
    await tap(find.bySemanticsLabel(Texts.mute));
    expect(audio.room!.localParticipant!.isMicrophoneEnabled(), isTrue);
    await tap(find.bySemanticsLabel(Texts.speaker));
    expect(await hears(), greaterThan(0.05));
    await tap(find.bySemanticsLabel(Texts.speaker));

    var worst = 1.0;
    while (DateTime.now().difference(start).inSeconds < int.parse(seconds)) {
      expect(call()?.state, CallState.connected);
      final level = await hears();
      if (level < worst) worst = level;
    }
    say('CALL the quietest second was $worst');
    await tap(find.bySemanticsLabel(Texts.endCall));
    await until(() => call() == null);
    expect(audio.room, isNull, reason: 'the microphone is off');
    await until(() => find.byType(CallScreen).evaluate().isEmpty);

    // The other person calls back, and hangs up.
    await until(() => call()?.incoming ?? false);
    await picture('call_rings');
    await tap(find.bySemanticsLabel(Texts.answer));
    await tap(find.text(Texts.continueOn));
    await until(() => call()?.state == CallState.connected);
    await tester.pump(const Duration(seconds: 2));
    final again = await hears();
    say('CALL hears $again');
    expect(again, greaterThan(0.05));
    await until(() => call() == null);
    expect(audio.room, isNull);

    final calls = app.read(storeProvider).calls;
    expect(calls, hasLength(2));
    say('CALL done');
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  }, timeout: const Timeout(Duration(minutes: 15)));
}
