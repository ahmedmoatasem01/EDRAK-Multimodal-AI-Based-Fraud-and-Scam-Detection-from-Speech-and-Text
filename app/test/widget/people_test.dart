import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/contacts/add_person_page.dart';
import 'package:edrak/features/contacts/people_page.dart';
import 'package:edrak/features/contacts/person_row.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../picture_data.dart';
import 'open_app.dart';

void main() {
  bool works(WidgetTester tester, String button) =>
      tester
          .widget<EdrakPillButton>(find.widgetWithText(EdrakPillButton, button))
          .onTap !=
      null;

  Future<void> type(OpenApp app, String text) async {
    await app.tester.enterText(find.byType(EditableText), text);
    await app.wait();
  }

  Future<void> open(OpenApp app, String page) async {
    GoRouter.of(app.tester.element(find.byType(ChatsPage, skipOffstage: false)))
        .push(page)
        .ignore();
    await app.wait();
  }

  test('saved people by name, and nobody blocked for a call', () {
    final data = StoreData(
      people: {
        for (final one in [
          person('1', 'Mona'),
          person('2', 'أحمد'),
          person('3', 'Bank', saved: false),
          person('4', 'Ali', blocked: true),
          person('5', 'Gone'),
        ])
          one.accountId: one,
      },
      gone: const {'5'},
    );
    List<String> names({bool forCall = false, String search = ''}) => [
      for (final one in peopleToShow(data, forCall: forCall, search: search))
        one.name,
    ];
    expect(names(), ['Ali', 'Mona', 'أحمد']);
    expect(names(forCall: true), ['Mona', 'أحمد']);
    expect(names(search: 'احمد'), ['أحمد']);
    expect(names(search: 'MO'), ['Mona']);
  });

  for (final (size, text) in sizes) {
    testWidgets('every button of "New chat" at $size, text $text', (
      tester,
    ) async {
      final app = await OpenApp.start(
        tester,
        script: Script.empty,
        size: size,
        text: text,
      );
      await app.tap(find.bySemanticsLabel(Texts.newChat));
      expect(find.byType(PeoplePage), findsOneWidget);
      expect(find.text(Texts.noContacts), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back));
      expect(find.byType(PeoplePage), findsNothing);

      await app.tap(find.bySemanticsLabel(Texts.newChat));
      // An address in the search field is taken along.
      await type(app, 'nobody@mail.example');
      expect(find.text(Texts.nothingFound), findsOneWidget);
      await app.tap(find.text(Texts.addByEmail));
      expect(find.byType(AddPersonPage), findsOneWidget);
      await app.tap(find.text(Texts.find));
      expect(find.text(Texts.noAccount), findsOneWidget);
      await type(app, 'mona@');
      expect(find.text(Texts.noAccount), findsNothing);
      expect(works(tester, Texts.find), isFalse);

      await type(app, 'hr@mail.example');
      await app.tap(find.text(Texts.find));
      expect(find.text(Texts.notInContacts), findsOneWidget);
      expect(works(tester, Texts.save), isFalse);
      await app.tap(find.bySemanticsLabel(Texts.back));
      expect(find.text(Texts.find), findsOneWidget);
      await app.tap(find.text(Texts.find));

      await type(app, ' The recruiter ');
      await app.tap(find.text(Texts.save));
      expect(find.text('The recruiter'), findsOneWidget);
      expect(find.text(Texts.notInContacts), findsNothing);
      expect(find.text(Texts.save), findsNothing);
      await app.tap(find.text(Texts.message));
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.text('The recruiter'), findsOneWidget);

      // Back leads to the chats, not to the search. The person is in the list now.
      await app.tap(find.bySemanticsLabel(Texts.back));
      expect(find.byType(ChatsPage), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.newChat));
      await app.tap(find.byType(PersonRow));
      expect(find.byType(ChatScreen), findsOneWidget);
      await app.close();
    });
  }

  testWidgets('a chat with somebody who is not saved', (tester) async {
    final app = await OpenApp.start(tester, script: Script.empty);
    await open(app, Routes.addPerson);
    await type(app, 'hr@mail.example');
    await app.tap(find.text(Texts.find));
    await app.tap(find.text(Texts.message));
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(app.data.people.values.single.saved, isFalse);
    // Not in the list of contacts.
    await app.tap(find.bySemanticsLabel(Texts.back));
    await app.tap(find.bySemanticsLabel(Texts.newChat));
    expect(find.text(Texts.noContacts), findsOneWidget);
    await app.close();
  });

  testWidgets('"New call" calls', (tester) async {
    final app = await OpenApp.start(tester);
    await app.until(() => app.data.people.values.any((one) => one.saved));
    await app.tap(find.bySemanticsLabel(Texts.calls));
    await app.tap(find.bySemanticsLabel(Texts.newCall));
    final first = peopleToShow(app.data, forCall: true).first;
    await app.tap(find.bySemanticsLabel(Texts.callPerson(first.name)));
    expect(find.byType(CallScreen), findsOneWidget);
    expect(
      app.data.chats[app.data.call!.conversationId]!.accountId,
      first.accountId,
    );
    await app.acceptNotice();
    await app.tap(find.bySemanticsLabel(Texts.endCall));
    await app.callIsOver();
    expect(find.byType(CallScreen), findsNothing);
    expect(find.byType(PeoplePage), findsNothing);

    await app.tap(find.bySemanticsLabel(Texts.newCall));
    await app.tap(find.text(Texts.addByEmail));
    await type(app, 'hr@mail.example');
    await app.tap(find.text(Texts.find));
    await app.tap(find.text(Texts.call));
    expect(find.byType(CallScreen), findsOneWidget);
    await app.acceptNotice();
    await app.tap(find.bySemanticsLabel(Texts.endCall));
    await app.callIsOver();
    await app.close();
  });

  for (final script in Script.values) {
    testWidgets('it works with the script "${script.label}"', (tester) async {
      final app = await OpenApp.start(tester, script: script);
      await open(app, Routes.newChat);
      await app.wait(const Duration(seconds: 3));
      final people = peopleToShow(app.data);
      expect(
        find.byType(PersonRow, skipOffstage: false),
        findsNWidgets(people.length),
      );
      // The call of a script comes over everything.
      final called = app.data.call != null;
      expect(find.byType(CallScreen), called ? findsOneWidget : findsNothing);
      if (people.isNotEmpty && !called) {
        await app.tap(find.byType(PersonRow).first);
        await app.wait(const Duration(seconds: 3));
        expect(find.byType(ChatScreen), findsOneWidget);
      }
      await app.close();
    });
  }

  testWidgets('without a connection it says so', (tester) async {
    final app = await OpenApp.start(tester, script: Script.offline);
    await app.until(() => app.container.read(storeProvider).online);
    await open(app, Routes.addPerson);
    await type(app, 'hr@mail.example');
    await app.until(() => !app.data.online, seconds: 60);
    await tester.tap(find.text(Texts.find));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(Texts.noConnection), findsOneWidget);
    await app.wait(const Duration(seconds: 4));
    await app.close();
  });
}
