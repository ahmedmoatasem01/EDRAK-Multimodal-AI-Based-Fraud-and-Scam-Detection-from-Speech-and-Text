import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/design/widgets/check_row.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/join/join_page.dart';
import 'package:edrak/features/join/sign_in_page.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'open_app.dart';

void main() {
  Future<void> type(OpenApp app, String text) async {
    await app.tester.enterText(find.byType(EditableText), text);
    await app.wait();
  }

  bool works(WidgetTester tester, String button) =>
      tester
          .widget<EdrakPillButton>(find.widgetWithText(EdrakPillButton, button))
          .onTap !=
      null;

  Future<void> toTheCode(OpenApp app, String email) async {
    await app.tap(find.text(Texts.useEmail));
    await type(app, email);
    await app.tap(find.text(Texts.sendCode));
    expect(find.text(Texts.enterCode(email)), findsOneWidget);
  }

  Future<void> agree(OpenApp app) async {
    await app.tap(find.byType(EdrakCheckRow).first);
    await app.tap(find.byType(EdrakCheckRow).last);
    await app.tap(find.text(Texts.agree));
  }

  for (final (size, text) in sizes) {
    testWidgets('a new account, every button, at $size, text $text', (
      tester,
    ) async {
      final app = await OpenApp.start(
        tester,
        at: Routes.welcome,
        size: size,
        text: text,
      );
      await app.tap(find.text(Texts.useEmail));
      expect(find.byType(SignInPage), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back));
      expect(find.byType(WelcomeScreen), findsOneWidget);

      await app.tap(find.text(Texts.useEmail));
      expect(works(tester, Texts.sendCode), isFalse);
      for (final no in ['new', 'new@', 'new@mail', 'n ew@mail.example']) {
        await type(app, no);
        expect(works(tester, Texts.sendCode), isFalse, reason: no);
      }
      await type(app, ' new@mail.example ');
      await app.tap(find.text(Texts.sendCode));
      expect(find.text(Texts.enterCode('new@mail.example')), findsOneWidget);
      await app.tap(find.text(Texts.sendAgain));
      expect(find.text(Texts.codeSent), findsOneWidget);

      await app.tap(find.bySemanticsLabel(Texts.back));
      expect(find.text(Texts.sendCode), findsOneWidget);
      await app.tap(find.text(Texts.sendCode));

      await type(app, '12345');
      expect(works(tester, Texts.continueOn), isFalse);
      // The sixth digit sends it. This account is new.
      await type(app, '123456');
      expect(find.text(Texts.enterInvite), findsOneWidget);
      await type(app, 'wrong');
      await app.tap(find.text(Texts.continueOn));
      expect(find.text(Texts.wrongInvite), findsOneWidget);
      await type(app, 'friend');
      expect(find.text(Texts.wrongInvite), findsNothing);
      await app.tap(find.text(Texts.continueOn));

      expect(find.byType(JoinPage), findsOneWidget);
      expect(find.text(Texts.draft), findsOneWidget);
      for (final part in Texts.privacy) {
        expect(find.text(part), findsOneWidget);
      }
      // Both are needed: the age, and the clear yes to the checking.
      expect(works(tester, Texts.agree), isFalse);
      await app.tap(find.byType(EdrakCheckRow).first);
      expect(works(tester, Texts.agree), isFalse);
      await app.tap(find.byType(EdrakCheckRow).last);
      expect(works(tester, Texts.agree), isTrue);
      await app.tap(find.byType(EdrakCheckRow).first);
      expect(works(tester, Texts.agree), isFalse);
      await app.tap(find.byType(EdrakCheckRow).first);

      await app.tap(find.text(Texts.notNow));
      expect(find.text(Texts.needsOkWhy), findsOneWidget);
      await app.tap(find.text(Texts.back));
      expect(works(tester, Texts.agree), isTrue);
      await app.tap(find.text(Texts.agree));

      expect(find.text(Texts.nameSeen), findsOneWidget);
      expect(app.data.me?.consentVersion, consentVersion);
      expect(works(tester, Texts.continueOn), isFalse);
      await type(app, '   ');
      expect(works(tester, Texts.continueOn), isFalse);
      await type(app, ' Omar ');
      await app.tap(find.text(Texts.continueOn));
      expect(find.byType(ChatsPage), findsOneWidget);
      expect(app.data.me?.displayName, 'Omar');
      await app.close();
    });
  }

  for (final script in Script.values) {
    testWidgets('joining works with the script "${script.label}"', (
      tester,
    ) async {
      final app = await OpenApp.start(
        tester,
        script: script,
        at: Routes.welcome,
      );
      Future<void> step(String button, Finder next) async {
        await app.tap(find.text(button));
        await app.until(() => next.evaluate().isNotEmpty, seconds: 20);
        await app.wait();
      }

      await app.tap(find.text(Texts.useEmail));
      await type(app, 'new@mail.example');
      await step(Texts.sendCode, find.text(Texts.sendAgain));
      await type(app, '123456');
      await app.until(
        () => find.text(Texts.enterInvite).evaluate().isNotEmpty,
        seconds: 20,
      );
      await type(app, 'friend');
      await step(Texts.continueOn, find.text(Texts.agree));
      await app.tap(find.byType(EdrakCheckRow).first);
      await app.tap(find.byType(EdrakCheckRow).last);
      await app.tap(find.text(Texts.agree));
      // The script "offline" loses the connection about here: then the person presses again.
      for (var i = 0; i < 8; i++) {
        if (find.text(Texts.nameSeen).evaluate().isNotEmpty) break;
        await app.wait(const Duration(seconds: 3));
        if (find.text(Texts.noConnection).evaluate().isNotEmpty) {
          await app.tap(find.text(Texts.agree));
        }
      }
      expect(find.text(Texts.nameSeen), findsOneWidget);
      await type(app, 'Omar');
      for (var i = 0; i < 8; i++) {
        if (find.byType(ChatsPage).evaluate().isNotEmpty) break;
        await app.tap(find.text(Texts.continueOn));
        await app.wait(const Duration(seconds: 3));
      }
      expect(find.byType(ChatsPage), findsOneWidget);
      await app.close();
    });
  }

  testWidgets('wrong, old and too many codes', (tester) async {
    final app = await OpenApp.start(tester, at: Routes.welcome);
    await toTheCode(app, 'nour@mail.example');
    for (final left in [4, 3, 2, 1]) {
      await type(app, '000000');
      expect(find.text(Texts.wrongCode(left)), findsOneWidget);
      expect(works(tester, Texts.continueOn), isFalse);
    }
    await type(app, '000000');
    expect(find.text(Texts.oldCode), findsOneWidget);
    await app.tap(find.text(Texts.sendAgain));
    // A new code has its own five tries.
    await type(app, '000000');
    expect(find.text(Texts.wrongCode(4)), findsOneWidget);
    await type(app, '111111');
    expect(find.text(Texts.oldCode), findsOneWidget);
    // An account that is known goes straight to the chats.
    await type(app, '١٢٣٤٥٦');
    expect(find.byType(ChatsPage), findsOneWidget);
    await app.close();
  });

  testWidgets('Google: a new account needs only the invite', (tester) async {
    final app = await OpenApp.start(
      tester,
      at: Routes.welcome,
      google: () async => 'new',
    );
    await app.tap(find.text(Texts.continueWithGoogle));
    expect(find.text(Texts.enterInvite), findsOneWidget);
    await app.tap(find.bySemanticsLabel(Texts.back));
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await app.tap(find.text(Texts.continueWithGoogle));
    await type(app, 'friend');
    await app.tap(find.text(Texts.continueOn));
    await agree(app);
    expect(find.text(Texts.nameSeen), findsOneWidget);
    await app.close();
  });

  testWidgets('Google: closing its window changes nothing', (tester) async {
    final app = await OpenApp.start(
      tester,
      at: Routes.welcome,
      google: () async => null,
    );
    await app.tap(find.text(Texts.continueWithGoogle));
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.text(Texts.wentWrong), findsNothing);
    await app.close();
  });

  testWidgets('no consent, no chats: also not after coming back', (
    tester,
  ) async {
    final app = await OpenApp.start(tester, at: Routes.welcome);
    await toTheCode(app, 'new@mail.example');
    await type(app, '123456');
    await type(app, 'friend');
    await app.tap(find.text(Texts.continueOn));
    await app.tap(find.text(Texts.notNow));
    // The back button of the phone goes to the question, not around it.
    await tester.binding.handlePopRoute();
    await app.wait();
    expect(find.text(Texts.agree), findsOneWidget);
    await tester.binding.handlePopRoute();
    await app.wait();
    await app.tap(find.text(Texts.leave));
    expect(find.byType(WelcomeScreen), findsOneWidget);
    // The account is known now, but it has agreed to nothing.
    await app.tap(find.text(Texts.continueWithGoogle));
    expect(find.text(Texts.agree), findsOneWidget);
    await agree(app);
    // The app was closed before the name was given.
    GoRouter.of(tester.element(find.byType(JoinPage))).go(Routes.welcome);
    await app.wait();
    await app.tap(find.text(Texts.continueWithGoogle));
    expect(find.text(Texts.nameSeen), findsOneWidget);
    await app.close();
  });
}
