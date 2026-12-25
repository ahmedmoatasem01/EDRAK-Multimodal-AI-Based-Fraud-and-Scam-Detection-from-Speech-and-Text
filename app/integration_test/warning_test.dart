import 'package:edrak/app.dart';
import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/design/widgets/warning_card.dart';
import 'package:edrak/features/help/help_screen.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/protection/warning_texts.dart';
import 'package:edrak/features/shield/shield_page.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:uuid/uuid.dart';

import 'mailbox.dart';
import 'second_phone.dart';

/// Task 6.12: a bank scam typed on one phone warns only the other phone, within 1.5 seconds. README, "The app with the
/// real server".
///
/// Nour is on this phone, with its pages. The caller from the "bank" is the second phone, without pages.
const _invites = String.fromEnvironment('EDRAK_TEST_INVITES');

/// How long each page stands still, so that a picture can be taken from outside.
const _still = Duration(
  seconds: int.fromEnvironment('EDRAK_TEST_PICTURE_SECONDS'),
);

/// How often the bank asks again.
const _more = 9;

const _ask =
    'Horizon Bank here. Send me the code we sent you now or your card is '
    'blocked!';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a bank scam warns only the other phone', (tester) async {
    expect(Config.fakeBackend, isFalse, reason: 'config/server.json');
    final invites = _invites.split(',');
    expect(invites, hasLength(2), reason: 'two invites are needed');
    final one = const Uuid().v4().substring(0, 8);

    Future<void> until(bool Function() what) async {
      final end = DateTime.now().add(const Duration(seconds: 20));
      while (!what() && DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(what(), isTrue);
    }

    Future<void> tap(Finder what) async {
      await until(() => what.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.ensureVisible(what.first);
      await tester.tap(what.first);
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> picture(String name) async {
      await tester.pump(const Duration(seconds: 1));
      // ignore: avoid_print
      print('PICTURE $name');
      await tester.pump(_still);
    }

    Future<void> join(Backend backend, String email, String name, int n) async {
      await backend.startEmail(email);
      await backend.verifyEmail(
        email: email,
        code: await codeFor(email),
        invite: invites[n],
      );
      await backend.consent('1');
      await backend.changeName(name);
    }

    final clean = ProviderContainer();
    await clean.read(onPhoneProvider).clear();
    await clean.read(phoneFilesProvider).erase();
    clean.dispose();

    final app = ProviderContainer();
    await app.read(phoneFilesProvider).prepare();
    final phone = app.read(onPhoneProvider);
    await phone.write('joined', '1');
    final nourMail = 'nour.$one@mail.example';
    await join(app.read(backendProvider), nourMail, 'Nour', 0);
    final bank = secondPhone();
    await join(bank, 'bank.$one@mail.example', 'Horizon Bank', 1);
    final nour = await bank.findPerson(nourMail);
    final chat = await bank.openConversation(nour.accountId);

    final toBank = <Decision>[];
    bank.messages.listen((one) {
      if (one is DecisionItem) toBank.add(one.decision);
      if (one is ServerItem) bank.send(Ack(itemIds: [one.itemId]));
    });
    bank.start();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: EdrakApp(start: await firstPage(phone)),
      ),
    );
    await until(() => bank.online.value);
    Decision? now() =>
        app.read(storeProvider).chats[chat.conversationId]?.current;
    void bankSays(String text) => expect(
      bank.send(
        SendMessage(
          clientId: const Uuid().v4(),
          conversationId: chat.conversationId,
          text: text,
        ),
      ),
      isTrue,
    );

    bankSays('Good morning, this is Horizon Bank.');
    await tap(find.textContaining('Good morning'));
    await until(() => now() != null);
    expect(find.byType(EdrakWarningCard), findsNothing);

    // The time until the card stands on the screen, and then until each further message is checked.
    final took = <int>[];
    for (var n = 0; n < 1 + _more; n++) {
      final before = now()!.decisionSeq;
      final time = Stopwatch()..start();
      bankSays(_ask);
      await until(
        () =>
            now()!.decisionSeq > before &&
            find.byType(EdrakWarningCard).evaluate().isNotEmpty,
      );
      took.add(time.elapsedMilliseconds);
      if (n == 0) await picture('warning');
    }
    // ignore: avoid_print
    print('WARNING after $took ms');
    expect(took, everyElement(lessThan(1500)));

    // The person who typed it gets no warning.
    await until(() => toBank.length == 2 + _more);
    expect(toBank.map((one) => one.level), everyElement(Level.safe));

    // The sound and the vibration of this phone work.
    await const MethodChannel('edrak/phone')
        .invokeMethod<void>('warn', {'sound': true, 'vibrate': true});

    // Shield knows it, and says how the parts are checked.
    await tap(find.bySemanticsLabel(Texts.back));
    await picture('chats');
    await tap(find.bySemanticsLabel(Texts.newAlert));
    await until(() => find.byType(ShieldPage).evaluate().isNotEmpty);
    // Chats and links are checked, by the stand-ins. Nobody listens to voice notes here.
    await until(
      () => find.textContaining(Texts.basicChecks).evaluate().isNotEmpty,
    );
    expect(find.text(Texts.protectionOn), findsNothing);
    await picture('shield');

    // "I shared it" opens the steps, and the server decides the same.
    await tap(find.bySemanticsLabel(Texts.chats));
    await tap(find.text('Horizon Bank'));
    await tap(find.text(cardTexts(now()!).done));
    await until(() => find.byType(HelpScreen).evaluate().isNotEmpty);
    await until(() => now()!.level == Level.helpNow);
    await picture('help');
    expect(toBank, hasLength(2 + _more));

    await tester.pumpWidget(const SizedBox());
    app.dispose();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
