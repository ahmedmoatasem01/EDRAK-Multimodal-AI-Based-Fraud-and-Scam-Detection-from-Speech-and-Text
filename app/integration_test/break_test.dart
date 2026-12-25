import 'package:edrak/app.dart';
import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/features/shell/offline_line.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:uuid/uuid.dart';

import 'mailbox.dart';

/// Task 5.1: the app comes back by itself after airplane mode and after a restart of the server. It cannot do either
/// itself, so `tools/break_test.py` reads the lines that start with "DO" and does it.
const _invite = String.fromEnvironment('EDRAK_TEST_INVITES');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('comes back after every break', (tester) async {
    expect(Config.fakeBackend, isFalse, reason: 'config/server.json');
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final phone = container.read(onPhoneProvider);
    await phone.write('refresh_token', null);
    final backend = container.read(backendProvider);
    final email = 'nour.${const Uuid().v4().substring(0, 8)}@mail.example';
    await backend.startEmail(email);
    await backend.verifyEmail(
      email: email,
      code: await codeFor(email),
      invite: _invite,
    );
    await backend.consent(consentVersion);
    await backend.changeName('Nour');
    await phone.write('joined', 'yes');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: EdrakApp(start: await firstPage(phone)),
      ),
    );

    Future<void> until(Finder what, {required bool there}) async {
      final watch = Stopwatch()..start();
      while (what.evaluate().isNotEmpty != there &&
          watch.elapsed.inSeconds < 50) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(what, there ? findsWidgets : findsNothing);
      // Whole seconds are enough.
      // ignore: avoid_print
      print(
        'AFTER ${watch.elapsedMilliseconds} ms: ${there ? 'there' : 'gone'}',
      );
    }

    final offline = find.byType(OfflineLine);
    await until(find.byType(ChatsPage), there: true);
    await until(find.text(Texts.noChats), there: true);
    await until(offline, there: false);
    for (final (away, back) in [
      ('stop the server', 'start the server'),
      ('airplane mode on', 'airplane mode off'),
      ('stop the server', 'start the server'),
    ]) {
      // ignore: avoid_print
      print('DO $away');
      await until(offline, there: true);
      expect(backend.online.value, isFalse);
      // ignore: avoid_print
      print('DO $back');
      await until(offline, there: false);
      expect(backend.online.value, isTrue);
      expect((await backend.profile()).displayName, 'Nour');
    }
    await backend.signOut();
    await phone.write('joined', null);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
