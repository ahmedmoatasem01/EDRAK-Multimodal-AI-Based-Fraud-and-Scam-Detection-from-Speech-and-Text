import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/widgets/pills.dart';
import 'package:edrak/design/widgets/warning_card.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/help/help_screen.dart';
import 'package:edrak/features/protection/details_sheet.dart';
import 'package:edrak/features/report/report_page.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

void main() {
  for (final (size, text) in sizes) {
    testWidgets('the details of a card and a pill at $size, text $text', (
      tester,
    ) async {
      final app = await openChat(
        tester,
        Script.bankScamChat,
        size: size,
        text: text,
      );
      await app.toTheEnd();
      await app.wait(const Duration(seconds: 2));
      final id = idOf(Script.bankScamChat);
      final level = app.data.chats[id]!.level;
      final reason = app.data.chats[id]!.current!.text;
      expect(reason, isNotEmpty);

      await app.tap(find.text("Don't skip the check"));
      expect(find.text(reason), findsOneWidget);
      await app.tap(find.text(Texts.reportIt));
      expect(find.byType(ReportPage), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back).last);

      await app.tap(find.text("Don't skip the check"));
      await app.tap(find.text(Texts.notScam));
      expect(find.text(Texts.thanksSaved), findsOneWidget);
      expect(find.text(Texts.notScam), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await app.wait();
      expect(find.byType(DetailsSheet), findsNothing);
      // The card is closed. The level stays.
      expect(find.byType(EdrakWarningCard), findsNothing);
      expect(app.data.chats[id]!.level, level);

      // The text of the pill opens the details, and "Show" the card.
      await app.tap(find.text('Asked you to skip a check'));
      expect(find.text(reason), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await app.wait();
      await app.tap(find.text(Texts.show));
      expect(find.byType(EdrakWarningCard), findsOneWidget);
      await app.close();
    });
  }

  testWidgets('the details of a caution between the messages', (tester) async {
    final app = await openChat(tester, Script.arabic);
    await app.toTheEnd();
    await app.wait(const Duration(seconds: 2));
    await app.tap(find.byType(EdrakCautionPill).last);
    final decision = tester
        .widget<DetailsSheet>(find.byType(DetailsSheet))
        .decision;
    expect(decision.level, Level.caution);
    expect(find.text(decision.text), findsOneWidget);
    await app.tap(find.text(Texts.notScam));
    expect(find.text(Texts.thanksSaved), findsOneWidget);
    await app.close();
  });

  testWidgets('Help now keeps a way to the details', (tester) async {
    final app = await openChat(tester, Script.bankScamChat);
    await app.toTheEnd();
    await app.wait(const Duration(seconds: 2));
    await app.tap(find.text('I skipped it'));
    expect(find.byType(HelpScreen), findsOneWidget);
    await app.tap(find.bySemanticsLabel(Texts.close));
    expect(app.data.chats[idOf(Script.bankScamChat)]!.level, Level.helpNow);
    await app.tap(find.text('You skipped a check'));
    expect(find.byType(DetailsSheet), findsOneWidget);
    await app.close();
  });

  testWidgets('the details in a call', (tester) async {
    final app = await OpenApp.start(tester, script: Script.bankScamCall);
    await app.answer();
    await app.until(() => (app.data.call!.warning?.slots.length ?? 0) == 2);
    await app.wait();
    await app.tap(find.text(Texts.hangUp));
    expect(find.byType(DetailsSheet), findsOneWidget);
    await app.tap(find.text(Texts.notScam));
    expect(app.data.call!.hidden, isTrue);
    await tester.tapAt(const Offset(10, 10));
    await app.wait();
    expect(find.byType(CallScreen), findsOneWidget);
    await app.tap(find.byType(EdrakWarningPill));
    expect(find.byType(DetailsSheet), findsOneWidget);
    // The call ends under the open sheet. Both go.
    await app.toTheEnd();
    await tester.tapAt(const Offset(10, 10));
    await app.callIsOver();
    await app.wait();
    expect(find.byType(CallScreen), findsNothing);
    await app.close();
  });

  testWidgets('without a connection nothing says "Saved"', (tester) async {
    final app = await openChat(tester, Script.bankScamChat);
    await app.toTheEnd();
    await app.wait(const Duration(seconds: 2));
    app.backend.breakFor(const Duration(seconds: 5));
    await app.tap(find.text("Don't skip the check"));
    await app.tap(find.text(Texts.notScam));
    expect(find.text(Texts.noConnection), findsOneWidget);
    expect(find.text(Texts.thanksSaved), findsNothing);
    await app.until(() => app.data.online);
    await app.tap(find.text(Texts.notScam));
    expect(find.text(Texts.thanksSaved), findsOneWidget);
    await app.close();
  });
}
