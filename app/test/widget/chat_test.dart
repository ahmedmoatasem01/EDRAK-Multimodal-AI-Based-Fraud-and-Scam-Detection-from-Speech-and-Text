import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/models/decision.dart';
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
import 'package:edrak/platform/note_microphone.dart';
import 'package:edrak/platform/note_speaker.dart';
import 'package:edrak/platform/phone_access.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../long_chat.dart';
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
  PhoneAccess? access,
  NoteMicrophone? microphone,
  NoteSpeaker? speaker,
  bool pilot = false,
}) async {
  final app = await OpenApp.start(
    tester,
    script: script,
    size: size,
    text: text,
    phone: phone,
    dial: dial,
    openLink: openLink,
    access: access,
    microphone: microphone,
    speaker: speaker,
    pilot: pilot,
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
      expect(find.bySemanticsLabel(RegExp('${Texts.read}\$')), findsWidgets);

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

  test('a caution stands once, and again only after something else', () {
    Decision fact(int seq, Level level, [String template = '']) =>
        warning(seq: seq, event: 'e$seq', level: level, template: template);
    const tip = 'caution:early_tip';
    final chat = Chat(
      'c',
      lines: [
        for (var seq = 1; seq <= 5; seq++) line(seq, ago(minute: seq), '$seq'),
      ],
      facts: {
        'e1': fact(1, Level.caution, tip),
        'e2': fact(2, Level.caution, tip),
        'e3': fact(3, Level.warn),
        'e4': fact(4, Level.caution, tip),
      },
      current: fact(5, Level.caution, tip),
    );
    final entries = entriesOf(chat);
    expect(
      [
        for (final (place, entry) in entries.indexed)
          if (entry is CautionEntry) place,
      ],
      [2, 6],
    );
    final places = placesOf(entries);
    for (final (place, entry) in entries.indexed) {
      expect(places(entry.key), place);
    }
    expect(places('line of nobody'), isNull);
  });

  test('the newest decision marks its message once, not twice', () {
    final chat = warnedChat().chats['chat-bank']!;
    expect(chat.facts[chat.current!.eventId], same(chat.current));
    final line = chat.lines.singleWhere((line) => line.eventId == 'e4');
    expect(chat.marksOf(line), hasLength(1));
  });

  test('a chat of 5,000 messages', () {
    final chat = longChat().chats['chat-bank']!;
    final entries = entriesOf(chat);
    expect(entries.whereType<LineEntry>(), hasLength(5000));
    expect(entries.whereType<DayEntry>(), hasLength(greaterThan(20)));
    expect({for (final entry in entries) entry.key}, hasLength(entries.length));
    DateTime? before;
    for (final entry in entries.whereType<DayEntry>()) {
      final day = entry.day.toLocal();
      if (before != null) {
        expect(DateTime(day.year, day.month, day.day).isAfter(before), isTrue);
      }
      before = DateTime(day.year, day.month, day.day);
    }
    final places = placesOf(entries);
    for (final place in [0, 1, 700, entries.length - 1]) {
      expect(places(entries[place].key), place);
    }
    // The marks of a message are the ones that every decision has for it, and those of the newest.
    final marked = chat.lines.firstWhere((line) => line.seq == 6);
    expect(chat.marksOf(marked), hasLength(1));
    expect(chat.marksOf(chat.lines.first), isEmpty);
    final more = chat.copyWith(
      current: warning(
        seq: 6000,
        event: 'e5000',
        marks: const [Mark(eventId: 'e6', start: 0, end: 4)],
      ),
    );
    expect(more.marksOf(marked), hasLength(2));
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
