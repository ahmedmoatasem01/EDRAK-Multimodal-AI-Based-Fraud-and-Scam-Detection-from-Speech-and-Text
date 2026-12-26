import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/design/widgets/check_row.dart';
import 'package:edrak/features/chat/chat_line_view.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/contacts/person_row.dart';
import 'package:edrak/features/report/missed_scam_page.dart';
import 'package:edrak/features/report/report_page.dart';
import 'package:edrak/features/shield/shield_page.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

void main() {
  Future<void> hold(OpenApp app, Finder what) async {
    await app.tester.ensureVisible(what);
    await app.wait();
    await app.tester.longPress(what);
    await app.wait();
  }

  Finder lines({required bool mine}) => find.byWidgetPredicate(
    (widget) => widget is ChatLineView && widget.line.mine == mine,
  );

  for (final (size, text) in sizes) {
    testWidgets('the menus and both reports at $size, text $text', (
      tester,
    ) async {
      final app = await openChat(
        tester,
        Script.normalChat,
        size: size,
        text: text,
      );
      await app.toTheEnd();
      await app.wait(const Duration(seconds: 2));
      final chat = app.data.chats[idOf(Script.normalChat)]!;
      final name = app.data.personOf(chat)!.displayName;

      // The menu of the chat: a message that EDRAK missed.
      await app.tap(find.bySemanticsLabel(Texts.more));
      await app.tap(find.text(Texts.reportScam));
      expect(find.text(Texts.whichMessage), findsOneWidget);
      expect(find.byType(EdrakCheckRow), findsWidgets);
      expect(
        find.byType(EdrakCheckRow),
        findsNWidgets(reportable(chat).length),
      );
      await app.tap(find.byType(EdrakCheckRow).first);
      await app.tap(find.text(Texts.send));
      expect(find.text(Texts.thanksSaved), findsOneWidget);
      await app.tap(find.text(Texts.ok));
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.byType(MissedScamPage), findsNothing);

      // The person.
      await app.tap(find.bySemanticsLabel(Texts.more));
      await app.tap(find.textContaining('Report ').last);
      expect(find.byType(ReportPage), findsOneWidget);
      await app.tap(find.text(Texts.send));
      expect(find.byType(ReportPage), findsOneWidget);
      for (final reason in [
        Texts.reasonScam,
        Texts.reasonFake,
        Texts.reasonAbuse,
        Texts.reasonOther,
      ]) {
        await app.tap(find.text(reason));
        final rows = tester.widgetList<EdrakCheckRow>(
          find.byType(EdrakCheckRow),
        );
        expect(
          [
            for (final row in rows)
              if (row.checked) row.text,
          ],
          [reason],
        );
      }
      await app.tap(find.text(Texts.send));
      expect(find.text(Texts.thanksSaved), findsOneWidget);
      await app.tap(find.text(Texts.ok));
      expect(find.byType(ChatScreen), findsOneWidget);

      // Block and unblock.
      await app.tap(find.bySemanticsLabel(Texts.more));
      await app.tap(find.text(Texts.block));
      expect(app.data.personOf(chat)!.blocked, isTrue);
      await app.tap(find.bySemanticsLabel(Texts.more));
      await app.tap(find.text(Texts.unblock).last);
      expect(app.data.personOf(chat)!.blocked, isFalse);
      expect(name, isNotEmpty);
      await app.close();
    });
  }

  testWidgets('the menu of a message', (tester) async {
    final app = await openChat(tester, Script.normalChat);
    await app.toTheEnd();
    await app.wait(const Duration(seconds: 2));
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final theirs = lines(mine: false).first;
    final line = tester.widget<ChatLineView>(theirs).line;
    await hold(
      app,
      find.descendant(
        of: theirs,
        matching: find.text(line.text!, findRichText: true),
      ),
    );
    await app.tap(find.text(Texts.copy));
    expect(copied, line.text);
    await hold(
      app,
      find.descendant(
        of: theirs,
        matching: find.text(line.text!, findRichText: true),
      ),
    );
    await app.tap(find.text(Texts.reportScam));
    // The message is chosen already.
    expect(find.text(Texts.whichMessage), findsNothing);
    expect(
      tester.widget<EdrakCheckRow>(find.byType(EdrakCheckRow)).checked,
      isTrue,
    );
    await app.tap(find.text(Texts.send));
    expect(find.text(Texts.thanksSaved), findsOneWidget);
    await app.tap(find.text(Texts.ok));

    final mine = lines(mine: true).first;
    final own = tester.widget<ChatLineView>(mine).line;
    await hold(
      app,
      find.descendant(
        of: mine,
        matching: find.text(own.text!, findRichText: true),
      ),
    );
    expect(find.text(Texts.copy), findsOneWidget);
    expect(find.text(Texts.reportScam), findsNothing);
    await app.close();
  });

  testWidgets('from Shield: first the chat, then the message', (tester) async {
    final app = await OpenApp.start(tester, at: '/shield');
    await app.toTheEnd();
    await app.tap(find.text(Texts.reportScam));
    expect(find.text(Texts.whichChat), findsOneWidget);
    await app.tap(find.byType(PersonRow).first);
    expect(find.text(Texts.whichMessage), findsOneWidget);
    await app.tap(find.bySemanticsLabel(Texts.back).last);
    await app.tap(find.byType(PersonRow).first);
    await app.tap(find.byType(EdrakCheckRow).first);
    await app.tap(find.text(Texts.send));
    await app.tap(find.text(Texts.ok));
    expect(find.byType(ShieldPage), findsOneWidget);
    expect(find.byType(MissedScamChatsPage), findsNothing);
    await app.close();
  });

  testWidgets('with no chat there is nothing to report', (tester) async {
    final app = await OpenApp.start(
      tester,
      script: Script.empty,
      at: '/shield',
    );
    await app.wait(const Duration(seconds: 2));
    await app.tap(find.text(Texts.reportScam));
    expect(find.text(Texts.nothingToReport), findsOneWidget);
    await app.close();
  });

  testWidgets('without a connection it says so, and nothing is "Saved"', (
    tester,
  ) async {
    final app = await openChat(tester, Script.normalChat);
    await app.toTheEnd();
    await app.wait(const Duration(seconds: 2));
    for (final (row, what) in [
      (Texts.reportScam, find.byType(EdrakCheckRow)),
      ('Report ', find.text(Texts.reasonFake)),
    ]) {
      app.backend.breakFor(const Duration(seconds: 6));
      await app.tap(find.bySemanticsLabel(Texts.more));
      await app.tap(find.textContaining(row).last);
      await app.tap(what.first);
      await app.tap(find.text(Texts.send));
      expect(find.text(Texts.noConnection), findsOneWidget);
      expect(find.text(Texts.thanksSaved), findsNothing);
      await app.until(() => app.data.online);
      await app.tap(find.text(Texts.send));
      expect(find.text(Texts.thanksSaved), findsOneWidget);
      await app.tap(find.text(Texts.ok));
    }
    await app.close();
  });
}
