import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/design/widgets/bubble.dart';
import 'package:edrak/design/widgets/pills.dart';
import 'package:edrak/design/widgets/voice_bubble.dart';
import 'package:edrak/features/chat/chat_entries.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/chat/standing.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/gallery/later_screen.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../picture_data.dart';
import 'open_app.dart';

String idOf(Script script) => GoldenConversation(script.conversations.first).id;

/// Opens the chat of [script] as soon as its first message is there.
Future<OpenApp> openChat(
  WidgetTester tester,
  Script script, {
  Size size = const Size(390, 844),
  double text = 1,
  OnPhone? phone,
  Future<bool> Function(String number)? dial,
  Future<bool> Function(Uri address)? openLink,
}) async {
  final app = await OpenApp.start(
    tester,
    script: script,
    size: size,
    text: text,
    phone: phone,
    dial: dial,
    openLink: openLink,
  );
  final id = idOf(script);
  await app.until(() => app.data.chats[id]?.lines.isNotEmpty ?? false);
  GoRouter.of(tester.element(find.byType(ChatsPage, skipOffstage: false)))
      .push('/chat/$id')
      .ignore();
  await app.wait();
  expect(find.byType(ChatScreen), findsOneWidget);
  return app;
}

void main() {
  for (final script in Script.values.where((s) => s.conversations.isNotEmpty)) {
    testWidgets('plays "${script.label}" to its end in the chat', (
      tester,
    ) async {
      final app = await openChat(tester, script);
      await app.toTheEnd();
      await app.wait(const Duration(seconds: 3));
      final chat = app.data.chats[idOf(script)]!;
      expect(chat.unread, 0, reason: 'the chat is open, so all is read');
      expect(
        find.byWidgetPredicate(
          (w) => w is EdrakBubble || w is EdrakVoiceBubble,
        ),
        findsWidgets,
      );
      await app.close();
    });
  }

  for (final (size, text) in sizes) {
    testWidgets('every button works at $size, text $text', (tester) async {
      final app = await openChat(
        tester,
        Script.normalChat,
        size: size,
        text: text,
      );
      await app.toTheEnd();
      for (final label in [Texts.recordVoiceNote]) {
        await app.tap(find.bySemanticsLabel(label));
        expect(find.byType(LaterScreen), findsOneWidget, reason: label);
        await app.tap(find.text('Back'));
      }
      await tester.enterText(find.byType(TextField), '  A new line  ');
      await app.wait();
      await app.tap(find.bySemanticsLabel(Texts.send));
      expect(find.text('A new line'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
      await app.wait(const Duration(seconds: 3));
      final line = app.data.chats[idOf(Script.normalChat)]!.last!;
      expect(line.state, LineState.sent);
      expect(find.bySemanticsLabel(Texts.read), findsWidgets);

      await app.tap(find.bySemanticsLabel(Texts.back));
      expect(find.byType(ChatsPage), findsOneWidget);
      await app.close();
    });
  }

  testWidgets('without a connection a message waits, and then goes out', (
    tester,
  ) async {
    final app = await openChat(tester, Script.offline);
    await app.until(() => !app.data.online);
    expect(find.text(Texts.offline), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'While offline');
    await app.wait();
    await app.tap(find.bySemanticsLabel(Texts.send));
    expect(find.text(Texts.sending), findsWidgets);
    await app.until(() => app.data.online);
    await app.wait(const Duration(seconds: 2));
    final mine = app.data.chats[idOf(Script.offline)]!.lines.where(
      (line) => line.text == 'While offline',
    );
    expect(mine.single.state, LineState.sent);
    await app.toTheEnd();
    await app.close();
  });

  testWidgets('a voice note plays, pauses and ends', (tester) async {
    final app = await openChat(tester, Script.notChecking);
    await app.until(() => find.byType(EdrakVoiceBubble).evaluate().isNotEmpty);
    final note = app.data.chats[idOf(Script.notChecking)]!.lines
        .firstWhere((line) => line.note != null)
        .note!;
    await app.tap(find.bySemanticsLabel(Texts.playVoiceNote).first);
    await app.wait();
    await app.tap(find.bySemanticsLabel(Texts.pauseVoiceNote));
    expect(find.bySemanticsLabel(Texts.pauseVoiceNote), findsNothing);
    await app.tap(find.bySemanticsLabel(Texts.playVoiceNote).first);
    await app.wait(Duration(seconds: note.durationS.ceil() + 1));
    expect(find.bySemanticsLabel(Texts.pauseVoiceNote), findsNothing);
    await app.toTheEnd();
    await app.close();
  });

  testWidgets('a text longer than 4,000 is cut, but not through an emoji', (
    tester,
  ) async {
    final app = await openChat(tester, Script.normalChat);
    await tester.enterText(find.byType(TextField), '${'a' * 3999}😀😀');
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'a' * (SendMessage.maxLength - 1),
    );
    await tester.enterText(find.byType(TextField), '');
    await app.toTheEnd();
    await app.close();
  });

  test('a day chip stands before the first message of each day', () {
    final chat = Chat(
      'c',
      typing: true,
      lines: [
        line(1, ago(days: 1, hour: 23), 'a'),
        line(2, ago(), 'b'),
        line(3, ago(hour: 8), 'the clock was wrong'),
      ],
    );
    expect(entriesOf(chat).map((entry) => entry.runtimeType), [
      DayEntry,
      LineEntry,
      DayEntry,
      LineEntry,
      LineEntry,
      TypingEntry,
    ]);
  });

  test('what stands under a name (rule R10)', () {
    Chat chat(List<String> badges, [Map<String, dynamic> facts = const {}]) =>
        Chat(
          'c',
          current: warning(badges: badges, facts: facts),
        );
    final Contact stranger = person('x', 'X', saved: false);
    expect(standingOf(person('x', 'X'), null), isNull);
    expect(
      standingOf(person('x', 'X', verified: true), null)?.text,
      Texts.verified,
    );
    expect(standingOf(stranger, null)?.text, Texts.notInContacts);
    expect(
      standingOf(stranger, chat(['unverified_brand_claim']))?.text,
      Texts.notVerified,
    );
    expect(
      standingOf(
        stranger,
        chat(['name_matches_saved_contact'], {'saved_contact': 'Mama'}),
      )?.text,
      "Uses Mama's name",
    );
  });

  testWidgets('the day chip says the day', (tester) async {
    final app = await openChat(tester, Script.normalChat);
    expect(find.widgetWithText(EdrakDayChip, Texts.today), findsOneWidget);
    await app.toTheEnd();
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    await app.close();
  });
}
