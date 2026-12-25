import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/search.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/design/theme.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/typing_dots.dart';
import 'package:edrak/features/chats/chat_row.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/shell/times.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../picture_data.dart';
import '../still_store.dart';
import 'open_app.dart';

void main() {
  Future<void> show(WidgetTester tester, StoreData data) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      withData(
        data,
        MaterialApp(
          theme: edrakTheme(),
          home: const Material(child: ChatsPage()),
        ),
      ),
    );
    await tester.pump();
  }

  List<String> names(WidgetTester tester) => [
    for (final row in tester.widgetList<ChatRow>(find.byType(ChatRow)))
      row.person.name,
  ];

  testWidgets(
    'the newest chat stands first, the marks stand where they belong',
    (tester) async {
      await show(tester, chatsOfThePicture);
      expect(names(tester).take(3), ['Horizon Bank', 'Mariam Adel', 'Mama']);
      final avatars = tester
          .widgetList<EdrakAvatar>(find.byType(EdrakAvatar))
          .where((avatar) => !avatar.me)
          .toList();
      expect(avatars.first.warned, isTrue);
      expect(avatars.first.saved, isFalse);
      expect(avatars.skip(1).any((avatar) => avatar.warned), isFalse);
      expect(find.byType(EdrakTypingDots), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('2 unread')), findsWidgets);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Mon'), findsNWidgets(2));
    },
  );

  testWidgets('the filters', (tester) async {
    await show(tester, chatsOfThePicture);
    await tester.tap(find.text(Texts.unread));
    await tester.pump(const Duration(seconds: 1));
    expect(names(tester), ['Mariam Adel', 'Mama']);
    await tester.tap(find.text(Texts.flagged));
    await tester.pump(const Duration(seconds: 1));
    expect(names(tester), ['Horizon Bank']);
    await tester.tap(find.text(Texts.all));
    await tester.pump(const Duration(seconds: 1));
    expect(names(tester), hasLength(7));
  });

  testWidgets('the search finds names and words, and shows the message', (
    tester,
  ) async {
    await show(tester, chatsOfThePicture);
    await tester.enterText(find.byType(TextField), 'mama');
    await tester.pump();
    expect(names(tester), ['Mama']);
    await tester.enterText(find.byType(TextField), 'LECTURE');
    await tester.pump();
    expect(names(tester), ['Sara Fathy']);
    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pump();
    expect(find.text(Texts.nothingFound), findsOneWidget);
  });

  test('two ways to write an Arabic word count as the same', () {
    expect(forSearch('أحمد'), forSearch('احمد'));
    expect(forSearch('مدرسة'), forSearch('مدرسه'));
    expect(forSearch('مُحَمَّد'), forSearch('محمد'));
  });

  test('the day is counted in nights, not in hours', () {
    final now = DateTime(2026, 12, 25, 0, 5);
    expect(dayName(DateTime(2026, 12, 24, 23, 59), now), 'Yesterday');
    expect(dayName(DateTime(2026, 12, 19, 12), now), 'Sat');
    expect(dayName(DateTime(2026, 12, 18, 12), now), '18 Dec');
    expect(dayName(DateTime(2025, 12, 25), now), '25 Dec 2025');
  });

  testWidgets('empty, and not empty before anybody knows', (tester) async {
    await show(tester, const StoreData());
    expect(find.text(Texts.noChats), findsNothing);
    await show(tester, const StoreData(loaded: true, online: true));
    await tester.pumpWidget(const SizedBox());
    await show(tester, const StoreData(loaded: true, online: true));
    expect(find.text(Texts.noChats), findsOneWidget);
  });

  testWidgets('without a connection the list stays and says so', (
    tester,
  ) async {
    await show(tester, chatsOfThePicture.copyWith(online: false));
    expect(find.text(Texts.offline), findsOneWidget);
    expect(names(tester), isNotEmpty);
  });

  for (final (size, text) in sizes) {
    testWidgets('a tap opens the chat at $size, text $text', (tester) async {
      final app = await OpenApp.start(
        tester,
        script: Script.bankScamChat,
        size: size,
        text: text,
      );
      await app.until(() => find.byType(ChatRow).evaluate().isNotEmpty);
      for (final filter in [Texts.unread, Texts.flagged, Texts.all]) {
        await app.tap(find.text(filter));
      }
      await app.tap(find.byType(ChatRow).first);
      expect(find.byType(ChatScreen), findsOneWidget);
      await app.close();
    });
  }

  for (final script in Script.values) {
    testWidgets('plays "${script.label}" to its end', (tester) async {
      final app = await OpenApp.start(tester, script: script);
      await app.toTheEnd();
      await app.callIsOver();
      await app.wait();
      if (script == Script.empty) {
        expect(find.text(Texts.noChats), findsOneWidget);
      } else {
        expect(find.byType(ChatRow), findsWidgets);
      }
      await app.close();
    });
  }
}
