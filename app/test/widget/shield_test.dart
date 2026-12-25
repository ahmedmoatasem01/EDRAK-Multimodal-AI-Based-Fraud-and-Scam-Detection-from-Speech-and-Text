import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/models/parts.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/widgets/warning_card.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/help/help_screen.dart';
import 'package:edrak/features/shield/alert_row.dart';
import 'package:edrak/features/shield/protection_card.dart';
import 'package:edrak/features/shield/shield_page.dart';
import 'package:edrak/features/report/missed_scam_page.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chat_test.dart' show idOf;
import 'open_app.dart';

void main() {
  final bank = idOf(Script.bankScamChat);

  for (final (size, text) in sizes) {
    testWidgets('every button of Shield at $size, text $text', (tester) async {
      final app = await OpenApp.start(
        tester,
        script: Script.bankScamChat,
        size: size,
        text: text,
      );
      await app.until(() => app.data.chats[bank]?.warned ?? false);
      expect(app.data.newAlert, isTrue);
      expect(find.bySemanticsLabel(Texts.newAlert), findsOneWidget);

      await app.tap(find.bySemanticsLabel(Texts.newAlert));
      expect(find.byType(ShieldPage), findsOneWidget);
      expect(find.text(Texts.protectionOn), findsOneWidget);
      // Opening Shield clears the dot.
      expect(app.data.newAlert, isFalse);
      expect(find.bySemanticsLabel(Texts.newAlert), findsNothing);

      // With large text it lies below the end of the screen.
      final list = find.descendant(
        of: find.byType(ShieldPage),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text(Texts.reportScam),
        100,
        scrollable: list.first,
      );
      await app.tap(find.text(Texts.reportScam));
      expect(find.byType(MissedScamChatsPage), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back).last);
      await tester.drag(list.first, const Offset(0, 1000));
      await app.wait();

      // A row opens its warning, also when the card was closed.
      await app.tap(find.byType(AlertRow).first);
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.byType(EdrakWarningCard), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.hideWarning));
      expect(find.byType(EdrakWarningCard), findsNothing);
      await app.tap(find.bySemanticsLabel(Texts.back));
      await app.tap(find.byType(AlertRow).first);
      expect(find.byType(EdrakWarningCard), findsOneWidget);

      // Something was shared: the newest row opens Help now again.
      await app.tap(find.text(Texts.shared));
      await app.until(() => app.data.chats[bank]!.level == Level.helpNow);
      await app.tap(find.bySemanticsLabel(Texts.close));
      await app.tap(find.bySemanticsLabel(Texts.back));
      expect(find.byType(ShieldPage), findsOneWidget);
      await app.tap(find.text('You shared your code'));
      expect(find.byType(HelpScreen), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.close));
      expect(find.byType(ShieldPage), findsOneWidget);
      await app.toTheEnd();
      await app.close();
    });
  }

  for (final script in Script.values) {
    testWidgets('plays "${script.label}" to its end', (tester) async {
      final app = await OpenApp.start(tester, script: script, at: '/chats');
      await app.tap(find.bySemanticsLabel(Texts.shield));
      await app.toTheEnd();
      await app.callIsOver();
      final rows = find.byType(AlertRow, skipOffstage: false);
      if (app.data.alerts.isEmpty) {
        expect(rows, findsNothing);
      } else {
        expect(rows, findsWidgets);
      }
      expect(app.data.newAlert, isFalse);
      await app.close();
    });
  }

  testWidgets('a warning under another page keeps its dot', (tester) async {
    final app = await OpenApp.start(tester, script: Script.bankScamChat);
    await app.tap(find.bySemanticsLabel(Texts.shield));
    await app.tap(find.text(Texts.reportScam));
    await app.until(() => app.data.chats[bank]?.warned ?? false);
    await app.wait();
    expect(app.data.newAlert, isTrue);
    await app.tap(find.bySemanticsLabel(Texts.back));
    await app.wait();
    expect(app.data.newAlert, isFalse);
    await app.toTheEnd();
    await app.close();
  });

  testWidgets('while the app is not in front, a warning keeps its dot', (
    tester,
  ) async {
    final app = await OpenApp.start(tester, script: Script.bankScamChat);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await app.tap(find.bySemanticsLabel(Texts.shield));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await app.until(() => app.data.chats[bank]?.warned ?? false);
    await app.wait();
    expect(app.data.newAlert, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await app.wait();
    expect(app.data.newAlert, isFalse);
    await app.toTheEnd();
    await app.close();
  });

  testWidgets('without a connection protection is off', (tester) async {
    final app = await OpenApp.start(tester, script: Script.offline);
    await app.tap(find.bySemanticsLabel(Texts.shield));
    await app.until(() => !app.data.online);
    await app.wait();
    expect(find.text(Texts.protectionOff), findsOneWidget);
    expect(
      find.bySemanticsLabel('${Texts.calls}: ${Texts.notChecked}'),
      findsOneWidget,
    );
    expect(find.text(Texts.noWarnings), findsNothing);
    await app.until(() => app.data.online);
    // The second break follows after less than a second.
    await app.wait(const Duration(milliseconds: 200));
    expect(find.text(Texts.protectionOn), findsOneWidget);
    await app.toTheEnd();
    await app.close();
  });

  test('"Protection is on" only when real models check all three (R10)', () {
    Protection of(PartState chats, PartState notes, PartState calls) =>
        protectionOf(
          Parts(
            chats: chats,
            links: PartState.on,
            voiceNotes: notes,
            calls: calls,
          ),
        );
    const on = PartState.on;
    const basic = PartState.basic;
    const off = PartState.off;
    expect(of(on, on, on), Protection.on);
    expect(of(on, on, basic), Protection.some);
    expect(of(basic, on, on), Protection.some);
    expect(of(on, off, off), Protection.some);
    expect(of(basic, basic, basic), Protection.off);
    expect(of(off, off, off), Protection.off);
  });
}
