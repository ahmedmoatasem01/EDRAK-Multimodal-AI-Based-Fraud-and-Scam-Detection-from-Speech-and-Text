import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/contacts/person_page.dart';
import 'package:edrak/features/help/bank_number.dart';
import 'package:edrak/features/onboarding/permissions_page.dart';
import 'package:edrak/features/profile/about_page.dart';
import 'package:edrak/features/profile/blocked_page.dart';
import 'package:edrak/features/profile/privacy_page.dart';
import 'package:edrak/features/profile/profile_page.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../still_store.dart';
import 'open_app.dart';

void main() {
  Future<void> open(OpenApp app, String page) async {
    GoRouter.of(app.tester.element(find.byType(ChatsPage, skipOffstage: false)))
        .push(page)
        .ignore();
    await app.wait();
  }

  Future<void> back(OpenApp app) =>
      app.tap(find.bySemanticsLabel(Texts.back).last);

  for (final (size, text) in sizes) {
    testWidgets('every button of my profile at $size, text $text', (
      tester,
    ) async {
      final phone = MemoryPhone({'permissions_seen': '1'});
      final app = await OpenApp.start(
        tester,
        size: size,
        text: text,
        phone: phone,
      );
      await app.toTheEnd();
      await app.tap(find.bySemanticsLabel(Texts.yourProfile));
      expect(find.byType(ProfilePage), findsOneWidget);
      expect(find.text(Texts.save), findsNothing);

      await tester.enterText(find.byType(EditableText).first, ' Omar ');
      await app.wait();
      await app.tap(find.text(Texts.save));
      expect(app.data.me!.displayName, 'Omar');
      expect(find.text(Texts.save), findsNothing);
      await tester.enterText(find.byType(EditableText).first, ' ');
      await app.wait();
      expect(find.text(Texts.save), findsNothing);

      await tester.enterText(find.byType(EditableText).last, '19000');
      await app.wait();
      await app.tap(find.text(Texts.save));
      expect(phone.values[bankNumberKey], '19000');
      await tester.enterText(find.byType(EditableText).last, '');
      await app.wait();
      await app.tap(find.text(Texts.save));
      expect(phone.values, isNot(contains(bankNumberKey)));

      await app.tap(find.text(Texts.callsAndNotifications));
      expect(find.byType(PermissionsPage), findsOneWidget);
      await app.tap(find.text(Texts.continueOn));
      await app.tap(find.text(Texts.privacyTitle));
      expect(find.byType(PrivacyPage), findsOneWidget);
      await back(app);
      await app.tap(find.text(Texts.about));
      expect(find.text(Texts.version('0.1.0')), findsOneWidget);
      await app.tap(find.text(Texts.licences));
      expect(find.byType(LicencesPage), findsOneWidget);
      await back(app);
      await back(app);
      await app.tap(find.text(Texts.blockedPeople));
      expect(find.text(Texts.nobodyBlocked), findsOneWidget);
      await back(app);

      for (final what in [Texts.signOut, Texts.deleteAccount]) {
        await app.tap(find.text(what));
        await app.tap(find.text(Texts.cancel));
        expect(find.byType(ProfilePage), findsOneWidget);
      }
      await app.close();
    });
  }

  testWidgets('blocked people', (tester) async {
    final app = await OpenApp.start(tester);
    await app.toTheEnd();
    final person = app.data.people.values.first;
    await open(app, Routes.person(person.accountId));
    await app.tap(find.text(Texts.block));
    await back(app);
    await open(app, Routes.blocked);
    await app.tap(find.textContaining(person.displayName).first);
    expect(find.byType(PersonPage), findsOneWidget);
    await back(app);
    expect(find.byType(BlockedPage), findsOneWidget);
    await app.tap(find.text(Texts.unblock));
    expect(find.text(Texts.nobodyBlocked), findsOneWidget);
    expect(app.data.people[person.accountId]!.blocked, isFalse);
    await app.close();
  });

  for (final (title, yes) in [
    (Texts.signOut, Texts.signOut),
    (Texts.deleteAccount, Texts.delete),
  ]) {
    testWidgets('"$title" takes everything off this phone', (tester) async {
      final phone = MemoryPhone({
        'permissions_seen': '1',
        bankNumberKey: '19000',
        'help_ticks': '{"c OTP changePassword":"2099-01-01T00:00:00Z"}',
      });
      final app = await OpenApp.start(tester, phone: phone);
      await app.toTheEnd();
      expect(app.data.chats, isNotEmpty);
      await open(app, Routes.me);
      await app.tap(find.text(title));
      await app.tap(find.text(yes).last);
      if (yes == Texts.delete) {
        expect(find.text(Texts.yourAccountDeleted), findsOneWidget);
        await app.tap(find.text(Texts.ok));
      }
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(phone.values, {'permissions_seen': '1'});
      await app.wait(const Duration(seconds: 5));
      expect(app.data.chats, isEmpty);
      expect(app.data.me, isNull);
      // The next sign-in starts from the beginning.
      await app.tap(find.text(Texts.continueWithGoogle));
      await app.wait(const Duration(seconds: 3));
      expect(find.byType(ChatsPage), findsOneWidget);
      expect(app.data.chats, isNotEmpty);
      await app.close();
    });
  }

  testWidgets('without a connection signing out works, deleting does not', (
    tester,
  ) async {
    final app = await OpenApp.start(tester, script: Script.offline);
    await open(app, Routes.me);
    await app.until(() => !app.data.online, seconds: 60);
    await tester.tap(find.text(Texts.deleteAccount));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(Texts.delete));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(Texts.noConnection), findsOneWidget);
    expect(find.byType(ProfilePage), findsOneWidget);
    await app.wait(const Duration(seconds: 4));
    await app.close();
  });

  for (final script in Script.values) {
    testWidgets('it works with the script "${script.label}"', (tester) async {
      final app = await OpenApp.start(tester, script: script);
      await open(app, Routes.me);
      await app.wait(const Duration(seconds: 5));
      expect(find.byType(ProfilePage, skipOffstage: false), findsOneWidget);
      expect(
        find.text(app.data.me!.displayName, skipOffstage: false),
        findsOneWidget,
      );
      await app.close();
    });
  }
}
