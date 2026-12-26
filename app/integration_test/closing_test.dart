import 'package:edrak/app.dart';
import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:uuid/uuid.dart';

import 'mailbox.dart';
import 'second_phone.dart';

/// Tasks 8.2 and 8.5: a person is reported, the team suspends an account and opens it again, and the person deletes it.
/// `tools/closing_test.py` is the team: it reads the lines that start with "DO".
const _invites = String.fromEnvironment('EDRAK_TEST_INVITES');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('reported, suspended, opened again, deleted', (tester) async {
    expect(Config.fakeBackend, isFalse, reason: 'config/server.json');
    final invites = _invites.split(',');
    expect(invites, hasLength(2), reason: 'two invites are needed');
    final one = const Uuid().v4().substring(0, 8);

    Future<void> see(String text) async {
      final watch = Stopwatch()..start();
      while (find.text(text).evaluate().isEmpty &&
          watch.elapsed.inSeconds < 80) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(text), findsWidgets);
      // ignore: avoid_print
      print('AFTER ${watch.elapsedMilliseconds} ms: $text');
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> tap(Finder what) async {
      await tester.ensureVisible(what.last);
      await tester.tap(what.last);
      await tester.pump(const Duration(milliseconds: 600));
    }

    void team(String what) {
      // ignore: avoid_print
      print('DO $what');
    }

    Future<void> signIn(Backend backend, String email, [String? invite]) async {
      await backend.startEmail(email);
      // The email goes out after the answer, and an older one may still lie there.
      await Future<void>.delayed(const Duration(seconds: 2));
      await backend.verifyEmail(
        email: email,
        code: await codeFor(email),
        invite: invite,
      );
    }

    Future<void> join(Backend backend, String email, String name, int n) async {
      await signIn(backend, email, invites[n]);
      await backend.consent(consentVersion);
      await backend.changeName(name);
    }

    final clean = ProviderContainer();
    await clean.read(onPhoneProvider).clear();
    await clean.read(phoneFilesProvider).erase();
    clean.dispose();

    final app = ProviderContainer();
    addTearDown(app.dispose);
    await app.read(phoneFilesProvider).prepare();
    final phone = app.read(onPhoneProvider);
    var backend = app.read(backendProvider);
    final nourMail = 'nour.$one@mail.example';
    await join(backend, nourMail, 'Nour', 0);
    await phone.write('joined', 'yes');
    final sam = secondPhone();
    await join(sam, 'sam.$one@mail.example', 'Sam', 1);
    final chat = await backend.openConversation(
      (await backend.findPerson('sam.$one@mail.example')).accountId,
    );
    final nour = (await sam.findPerson(nourMail)).accountId;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: EdrakApp(start: '/report/${chat.accountId}'),
      ),
    );

    await see(Texts.reasonScam);
    await tap(find.text(Texts.reasonScam));
    await tap(find.text(Texts.send));
    await see(Texts.thanksSaved);
    team('reports ${chat.accountId}');

    team('suspend $nour');
    await see(Texts.suspended);
    team('picture suspended');
    await tester.pump(const Duration(seconds: 4));
    await tap(find.text(Texts.ok));
    await see(Texts.useEmail);
    // The old connection ended with the account.
    backend = app.read(backendProvider);
    await expectLater(
      signIn(backend, nourMail),
      throwsA(
        isA<BackendException>().having((it) => it.code, 'code', 'suspended'),
      ),
    );

    team('restore $nour');
    await tester.pump(const Duration(seconds: 8));
    await signIn(backend, nourMail);
    expect((await backend.profile()).displayName, 'Nour');
    await backend.deleteAccount();
    await expectLater(
      sam.findPerson(nourMail),
      throwsA(
        isA<BackendException>().having((it) => it.code, 'code', 'not_found'),
      ),
    );
    team('look for $nour');
    await tester.pump(const Duration(seconds: 8));
  }, timeout: const Timeout(Duration(minutes: 4)));
}
