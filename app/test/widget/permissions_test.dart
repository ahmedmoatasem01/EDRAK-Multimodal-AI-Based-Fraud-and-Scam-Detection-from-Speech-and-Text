import 'package:edrak/design/widgets/check_row.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/onboarding/permissions_page.dart';
import 'package:edrak/features/onboarding/phone_makers.dart';
import 'package:edrak/platform/phone_access.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../still_store.dart';
import '../test_phone.dart';
import 'open_app.dart';

void main() {
  bool ringWorks(WidgetTester tester) =>
      tester
          .widget<EdrakPillButton>(
            find.widgetWithText(EdrakPillButton, Texts.testRing),
          )
          .onTap !=
      null;

  for (final (size, text) in sizes) {
    testWidgets('every button of the permissions at $size, text $text', (
      tester,
    ) async {
      final phone = TestPhone(madeBy: 'samsung');
      final app = await OpenApp.start(
        tester,
        at: Routes.permissions,
        size: size,
        text: text,
        access: phone,
      );
      expect(find.text(Texts.allow), findsNWidgets(3));
      expect(find.text(Texts.samsungHelp), findsOneWidget);
      expect(ringWorks(tester), isFalse);

      // Yes to the notifications, no to the microphone.
      await app.tap(find.text(Texts.allow).first);
      expect(find.text(Texts.on), findsOneWidget);
      phone.answer = AccessState.refused;
      await app.tap(find.text(Texts.allow).first);
      expect(find.text(Texts.noMicrophone), findsOneWidget);
      await app.tap(find.text(Texts.settings));
      await app.tap(find.text(Texts.openSettings));
      phone.answer = AccessState.on;
      await app.tap(find.text(Texts.allow));
      expect(phone.did, [
        'ask notifications',
        'ask microphone',
        'settings microphone',
        'settings null',
        'ask fullScreen',
      ]);

      phone.did.clear();
      await app.tap(find.text(Texts.testRing));
      expect(find.text(Texts.rings), findsOneWidget);
      await app.tap(find.text(Texts.stop));
      expect(find.text(Texts.rings), findsNothing);
      expect(phone.did, ['ring 10', 'stop']);
      await app.tap(find.text(Texts.testRing));
      await app.wait(const Duration(seconds: 10));
      expect(find.text(Texts.testRing), findsOneWidget);

      await app.tap(find.text(Texts.continueOn));
      expect(find.byType(ChatsPage), findsOneWidget);
      await app.close();
    });
  }

  testWidgets('the settings change it while the page is open', (tester) async {
    final phone = TestPhone(
      states: {
        Access.notifications: AccessState.refused,
        Access.microphone: AccessState.on,
      },
    );
    final app = await OpenApp.start(
      tester,
      at: Routes.permissions,
      access: phone,
    );
    // This phone has no full-screen calls.
    expect(find.text(Texts.fullScreenWhy), findsNothing);
    expect(find.text(Texts.noNotifications), findsOneWidget);
    for (final now in [AccessState.ask, AccessState.on]) {
      phone.states[Access.notifications] = now;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await app.wait();
      // A phone that forgets the "no" does not bring the question back.
      expect(
        find.text(Texts.noNotifications),
        now == AccessState.on ? findsNothing : findsOneWidget,
      );
    }
    expect(ringWorks(tester), isTrue);
    await app.close();
  });

  testWidgets('it says so when nothing rang, and stops when it is left', (
    tester,
  ) async {
    final on = {for (final access in Access.values) access: AccessState.on};
    final silent = TestPhone(states: on, rings: false);
    var app = await OpenApp.start(
      tester,
      at: Routes.permissions,
      access: silent,
    );
    await app.tap(find.text(Texts.testRing));
    expect(find.text(Texts.noRing), findsOneWidget);
    expect(find.text(Texts.stop), findsNothing);
    await app.close();

    final loud = TestPhone(states: on);
    app = await OpenApp.start(tester, at: Routes.permissions, access: loud);
    await app.tap(find.text(Texts.testRing));
    await app.tap(find.text(Texts.continueOn));
    expect(loud.did.last, 'stop');
    await app.close();
  });

  testWidgets('it is asked once on a phone, after joining', (tester) async {
    final phone = MemoryPhone();
    var app = await OpenApp.start(tester, at: Routes.welcome, phone: phone);
    await app.tap(find.text(Texts.useEmail));
    await tester.enterText(find.byType(EditableText), 'new@mail.example');
    await app.tap(find.text(Texts.sendCode));
    await tester.enterText(find.byType(EditableText), '123456');
    await app.wait();
    await tester.enterText(find.byType(EditableText), 'friend');
    await app.tap(find.text(Texts.continueOn));
    await app.tap(find.byType(EdrakCheckRow).first);
    await app.tap(find.byType(EdrakCheckRow).last);
    await app.tap(find.text(Texts.agree));
    await tester.enterText(find.byType(EditableText), 'Omar');
    await app.tap(find.text(Texts.continueOn));
    expect(find.byType(PermissionsPage), findsOneWidget);
    await app.close();

    app = await OpenApp.start(tester, at: Routes.welcome, phone: phone);
    await app.tap(find.text(Texts.continueWithGoogle));
    expect(find.byType(ChatsPage), findsOneWidget);
    await app.close();
  });

  test('the six makers of the plan have a help', () {
    for (final maker in [
      'samsung',
      'Xiaomi',
      'OPPO',
      'realme',
      'vivo',
      'INFINIX',
    ]) {
      expect(PhoneMaker.of(maker), isNotNull, reason: maker);
    }
    expect(PhoneMaker.of('Google'), isNull);
    expect(PhoneMaker.of(''), isNull);
  });
}
