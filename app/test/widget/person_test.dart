import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/contacts/person_page.dart';
import 'package:edrak/router.dart';
import 'package:edrak/features/report/report_page.dart';
import 'package:edrak/features/chats/chat_row.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;

import '../picture_data.dart';
import '../still_store.dart';
import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

void main() {
  bool works(WidgetTester tester, String button) =>
      tester
          .widget<EdrakPillButton>(find.widgetWithText(EdrakPillButton, button))
          .onTap !=
      null;

  for (final (size, text) in sizes) {
    testWidgets('every button of a person at $size, text $text', (
      tester,
    ) async {
      final app = await openChat(
        tester,
        Script.normalChat,
        size: size,
        text: text,
      );
      await app.toTheEnd();
      final id = app.data.chats[idOf(Script.normalChat)]!.accountId!;
      Contact now() => app.data.people[id]!;
      final before = now().name;
      await app.tap(find.text(before).first);
      expect(find.byType(PersonPage), findsOneWidget);

      // My own name for the person, and then none.
      await tester.enterText(find.byType(EditableText), ' My friend ');
      await app.wait();
      await app.tap(find.text(Texts.save));
      expect(now().savedName, 'My friend');
      expect(find.text(Texts.ownName(now().displayName)), findsOneWidget);
      await app.tap(find.text(Texts.removeContact));
      expect(now().saved, isFalse);
      expect(find.text(Texts.notInContacts), findsOneWidget);
      expect(works(tester, Texts.save), isFalse);
      final name = now().name;

      await app.tap(find.text(Texts.block));
      expect(now().blocked, isTrue);
      expect(find.text(Texts.youBlocked(name)), findsOneWidget);
      expect(works(tester, Texts.call), isFalse);
      await app.tap(find.text(Texts.unblock));
      expect(now().blocked, isFalse);

      await app.tap(find.text(Texts.report(name)));
      expect(find.byType(ReportPage), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back).last);

      await app.tap(find.widgetWithText(EdrakPillButton, Texts.call));
      expect(find.byType(CallScreen), findsOneWidget);
      await app.acceptNotice();
      await app.tap(find.bySemanticsLabel(Texts.endCall));
      await app.callIsOver();

      GoRouter.of(tester.element(find.bySemanticsLabel(Texts.newCall)))
          .push(Routes.person(id))
          .ignore();
      await app.wait();
      await app.tap(find.widgetWithText(EdrakPillButton, Texts.message));
      expect(find.byType(ChatScreen), findsOneWidget);
      await app.tap(find.byType(PersonName).last);
      expect(find.byType(PersonPage), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back));
      expect(find.byType(ChatScreen), findsOneWidget);
      await app.close();
    });
  }

  for (final script in Script.values.where((s) => s.conversations.isNotEmpty)) {
    testWidgets('it works with the script "${script.label}"', (tester) async {
      final app = await openChat(tester, script);
      final person = app.data.personOf(app.data.chats[idOf(script)]!)!;
      GoRouter.of(tester.element(find.byType(ChatScreen)))
          .push(Routes.person(person.accountId))
          .ignore();
      await app.wait();
      expect(find.byType(PersonPage), findsOneWidget);
      expect(find.text(person.name), findsWidgets);
      await app.toTheEnd();
      await app.close();
    });
  }

  testWidgets('a verified business, and a deleted account', (tester) async {
    final bank = businessWithSites;
    Future<void> show({bool gone = false}) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        withData(
          StoreData(
            loaded: true,
            online: true,
            people: {bank.accountId: bank},
            gone: {if (gone) bank.accountId},
          ),
          MaterialApp(home: PersonPage(bank.accountId)),
        ),
      );
    }

    await show();
    expect(find.byType(EdrakSeal), findsOneWidget);
    expect(find.text(Texts.verifiedBusiness), findsOneWidget);
    for (final site in bank.officialDomains) {
      expect(find.text(site), findsOneWidget);
    }
    await show(gone: true);
    expect(find.text(Texts.accountDeleted), findsOneWidget);
    expect(find.byType(EdrakPillButton), findsNothing);
  });
}
