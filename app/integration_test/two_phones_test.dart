import 'dart:convert';
import 'dart:io';

import 'package:edrak/app.dart';
import 'package:edrak/config.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/server_backend.dart';
import 'package:edrak/design/widgets/check_row.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/system/system_page.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:uuid/uuid.dart';

/// Task 4.9: two phones find each other through the real server. README, "The app with the real server".
///
/// Nour's phone is this one, with every page and button. Mona's phone is the same connection without pages. The codes
/// come out of Mailpit, as a person would read them.
const _invites = String.fromEnvironment('EDRAK_TEST_INVITES');
const _mailbox = String.fromEnvironment(
  'EDRAK_TEST_MAILBOX',
  defaultValue: 'http://10.0.2.2:8025',
);

class _Memory implements OnPhone {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? _values.remove(key) : _values[key] = value;
}

Future<Map<String, dynamic>> _get(String address) async {
  final client = HttpClient();
  try {
    final answer = await (await client.getUrl(Uri.parse(address))).close();
    final text = await answer.transform(utf8.decoder).join();
    return jsonDecode(text) as Map<String, dynamic>;
  } finally {
    client.close();
  }
}

/// The newest code for this address, when it is not [old].
Future<String> _codeFor(String email, {String? old}) async {
  for (var tries = 0; tries < 50; tries++) {
    final found = await _get('$_mailbox/api/v1/search?query=to:$email');
    final mails = found['messages'] as List;
    if (mails.isNotEmpty) {
      final id = (mails.first as Map)['ID'];
      final mail = await _get('$_mailbox/api/v1/message/$id');
      final code = (mail['Text'] as String).substring(0, 6);
      if (code != old) return code;
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  throw StateError('no email came');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('two phones find each other', (tester) async {
    expect(Config.fakeBackend, isFalse, reason: 'config/server.json');
    final invites = _invites.split(',');
    expect(invites, hasLength(2), reason: 'two invites are needed');
    final one = const Uuid().v4().substring(0, 8);
    final nourMail = 'nour.$one@mail.example';
    final monaMail = 'mona.$one@mail.example';

    ServerBackend secondPhone() {
      final backend = ServerBackend(
        url: Config.serverUrl,
        phone: _Memory(),
        version: () async => '0.1.0',
      );
      addTearDown(backend.close);
      return backend;
    }

    Future<void> until(Finder what) async {
      for (var i = 0; i < 150 && what.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(what, findsWidgets);
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> tap(Finder what) async {
      await until(what);
      await tester.ensureVisible(what.first);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(what.first);
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> type(String text) async {
      await tester.enterText(find.byType(EditableText).last, text);
      await tester.pump(const Duration(milliseconds: 300));
    }

    // The app as `main` starts it, with what the phone remembers.
    Future<void> openApp() async {
      await tester.pumpWidget(const SizedBox());
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final start = await firstPage(container.read(onPhoneProvider));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          key: UniqueKey(),
          container: container,
          child: EdrakApp(start: start),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    // Nothing of an earlier run.
    final clean = ProviderContainer();
    for (final key in ['refresh_token', 'joined', 'permissions_seen']) {
      await clean.read(onPhoneProvider).write(key, null);
    }
    clean.dispose();

    // Mona joins on her phone.
    final mona = secondPhone();
    await mona.startEmail(monaMail);
    expect(
      await mona.verifyEmail(
        email: monaMail,
        code: await _codeFor(monaMail),
        invite: invites[0],
      ),
      isTrue,
    );
    await mona.consent(consentVersion);
    await mona.changeName('Mona');

    // Nour joins on this phone.
    await openApp();
    await until(find.byType(WelcomeScreen));
    expect(find.text(Texts.continueWithGoogle), findsNothing);
    await tap(find.text(Texts.useEmail));
    await type(nourMail);
    await tap(find.text(Texts.sendCode));
    await until(find.text(Texts.enterCode(nourMail)));
    final code = await _codeFor(nourMail);
    await type(code == '000000' ? '000001' : '000000');
    await until(find.text(Texts.wrongCode(4)));
    await type(code);
    await until(find.text(Texts.enterInvite));
    await type('not-an-invite');
    await tap(find.text(Texts.continueOn));
    await until(find.text(Texts.wrongInvite));
    await type(invites[1]);
    await tap(find.text(Texts.continueOn));
    await until(find.byType(EdrakCheckRow));
    await tap(find.byType(EdrakCheckRow).first);
    await tap(find.byType(EdrakCheckRow).last);
    await tap(find.text(Texts.agree));
    await until(find.text(Texts.nameSeen));
    await type('Nour Hassan');
    await tap(find.text(Texts.continueOn));
    await until(find.text(Texts.letRing));
    await tap(find.text(Texts.continueOn));
    await until(find.byType(ChatsPage));
    await until(find.text(Texts.noChats));

    // Nour finds Mona, saves her and opens the chat.
    await tap(find.bySemanticsLabel(Texts.newChat));
    await tap(find.text(Texts.addByEmail));
    await type('nobody.$one@mail.example');
    await tap(find.text(Texts.find));
    await until(find.text(Texts.noAccount));
    await type(monaMail);
    await tap(find.text(Texts.find));
    await until(find.text(Texts.save));
    expect(find.textContaining('Mona'), findsWidgets);
    await type('My sister');
    await tap(find.text(Texts.save));
    await tap(find.text(Texts.message));
    await until(find.text('My sister'));

    // And Mona finds Nour.
    final nour = await mona.findPerson(nourMail);
    expect(nour.displayName, 'Nour Hassan');
    final saved = await mona.saveContact(
      NewContact(accountId: nour.accountId, savedName: 'Nour'),
    );
    expect(saved.blocked, isFalse);
    final chat = await mona.openConversation(nour.accountId);
    expect(chat.accountId, nour.accountId);

    // The app was closed. It opens with the chats, and still knows Mona.
    await openApp();
    await until(find.byType(ChatsPage));
    expect(find.byType(WelcomeScreen), findsNothing);
    await tap(find.bySemanticsLabel(Texts.newChat));
    await until(find.text('My sister'));

    // Nour signs in on another phone. This one says why it is out.
    final other = secondPhone();
    final why = <SignedOutWhy>[];
    other.messages.listen((one) {
      if (one is SignedOut) why.add(one.why);
    });
    await other.startEmail(nourMail);
    final again = await _codeFor(nourMail, old: code);
    expect(await other.verifyEmail(email: nourMail, code: again), isFalse);
    expect((await other.contacts()).single.savedName, 'My sister');
    await openApp();
    await until(find.byType(SignedOutPage));
    expect(find.text(Texts.otherPhone), findsOneWidget);
    expect(why, isEmpty);
    await openApp();
    await until(find.byType(WelcomeScreen));
    await tester.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(minutes: 3)));
}
