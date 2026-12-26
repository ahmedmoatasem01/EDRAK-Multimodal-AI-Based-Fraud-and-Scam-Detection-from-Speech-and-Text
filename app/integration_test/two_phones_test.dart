import 'package:edrak/app.dart';
import 'package:edrak/config.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/server_backend.dart';
import 'package:edrak/design/widgets/check_row.dart';
import 'package:edrak/design/widgets/typing_dots.dart';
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

import 'mailbox.dart';

/// Tasks 4.9 and 5.5: two phones find each other through the real server, and write to each other. README, "The app with
/// the real server".
///
/// Nour's phone is this one, with every page and button. Mona's phone is the same connection without pages. The codes
/// come out of Mailpit, as a person would read them.
const _invites = String.fromEnvironment('EDRAK_TEST_INVITES');

class _Memory implements OnPhone {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<String?> need(String key) async => _values[key];

  @override
  Future<void> keep(String key, String value) async => _values[key] = value;

  @override
  Future<void> clear() async => _values.clear();

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? _values.remove(key) : _values[key] = value;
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
    ProviderContainer? running;
    Future<void> closeApp() async {
      await tester.pumpWidget(const SizedBox());
      if (running case final before?) {
        final files = before.read(phoneFilesProvider);
        before.dispose();
        await files.close();
      }
      running = null;
    }

    Future<void> openApp() async {
      await closeApp();
      final container = running = ProviderContainer();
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
    await clean.read(onPhoneProvider).clear();
    await clean.read(phoneFilesProvider).erase();
    clean.dispose();

    // Mona joins on her phone.
    final mona = secondPhone();
    await mona.startEmail(monaMail);
    expect(
      await mona.verifyEmail(
        email: monaMail,
        code: await codeFor(monaMail),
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
    final code = await codeFor(nourMail);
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

    // They write to each other. Mona's phone says what it has and what she read.
    final got = <MessageItem>[];
    var readByNour = 0;
    mona.messages.listen((one) {
      switch (one) {
        case MessageItem():
          got.add(one);
          mona.send(Ack(itemIds: [one.itemId]));
        case ChatStatus(:final readUpTo):
          readByNour = readUpTo;
        default:
          break;
      }
    });
    mona.start();
    Future<void> happens(bool Function() what) async {
      for (var i = 0; i < 150 && !what(); i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(what(), isTrue);
    }

    void monaSays(String text) => expect(
      mona.send(
        SendMessage(
          clientId: const Uuid().v4(),
          conversationId: chat.conversationId,
          text: text,
        ),
      ),
      isTrue,
    );

    // The tick is a part of its message, and "Not checked" can stand behind it.
    final sentTick = find.bySemanticsLabel(RegExp('\\b${Texts.sent}\\b'));
    final readTick = find.bySemanticsLabel(RegExp('\\b${Texts.read}\\b'));
    await happens(() => mona.online.value);
    await type('Hello Mona, it is me');
    await tap(find.bySemanticsLabel(Texts.send));
    await until(sentTick);
    await happens(() => got.isNotEmpty);
    expect(got.single.text, 'Hello Mona, it is me');
    // One tick until she read it, then two.
    expect(readTick, findsNothing);
    mona.send(Read(conversationId: chat.conversationId, upToSeq: got.last.seq));
    await until(readTick);
    expect(sentTick, findsNothing);
    mona.send(SendTyping(conversationId: chat.conversationId, on: true));
    await until(find.byType(EdrakTypingDots));
    monaSays('And here is Mona');
    await until(find.text('And here is Mona'));
    expect(find.byType(EdrakTypingDots), findsNothing);
    // The page is open, so it is read.
    await happens(() => readByNour == 2);

    // The app is closed while she writes. It opens with the chats, still knows her, and gets what came meanwhile.
    await closeApp();
    monaSays('Are you there?');
    monaSays('Call me later');
    await openApp();
    await until(find.byType(ChatsPage));
    expect(find.byType(WelcomeScreen), findsNothing);
    await until(find.textContaining('Call me later'));
    expect(readByNour, 2);
    await tap(find.textContaining('Call me later'));
    await until(find.text('Hello Mona, it is me'));
    expect(readTick, findsOneWidget);
    await until(find.text('Are you there?'));
    await happens(() => readByNour == 4);
    await openApp();
    await until(find.byType(ChatsPage));
    await tap(find.bySemanticsLabel(Texts.newChat));
    await until(find.text('My sister'));

    // Nour signs in on another phone. This one says why it is out.
    final other = secondPhone();
    final why = <SignedOutWhy>[];
    other.messages.listen((one) {
      if (one is SignedOut) why.add(one.why);
    });
    await other.startEmail(nourMail);
    final again = await codeFor(nourMail, old: code);
    expect(await other.verifyEmail(email: nourMail, code: again), isFalse);
    expect((await other.contacts()).single.savedName, 'My sister');
    // At once, over the live connection (task 5.1).
    await until(find.byType(SignedOutPage));
    expect(find.text(Texts.otherPhone), findsOneWidget);
    expect(why, isEmpty);
    await openApp();
    await until(find.byType(WelcomeScreen));
    await tester.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(minutes: 3)));
}
