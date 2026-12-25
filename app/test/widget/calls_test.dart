import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/theme.dart';
import 'package:edrak/features/calls/call_row.dart';
import 'package:edrak/features/calls/calls_page.dart';
import 'package:edrak/features/call/call_screen.dart';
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
    // Without this, the store of the page before would stay.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      withData(
        data,
        MaterialApp(
          theme: edrakTheme(),
          home: const Material(child: CallsPage()),
        ),
      ),
    );
    await tester.pump();
  }

  List<String> names(WidgetTester tester) => [
    for (final row in tester.widgetList<CallRow>(find.byType(CallRow)))
      row.person.name,
  ];

  testWidgets('the filters and the search', (tester) async {
    await show(tester, callsOfThePicture);
    expect(names(tester), [
      'Horizon Bank',
      'Mama',
      'Mariam Adel',
      'Youssef Samir',
      'Karim Nabil',
    ]);
    await tester.tap(find.text(Texts.missed));
    await tester.pump(const Duration(seconds: 1));
    expect(names(tester), ['Mariam Adel']);
    await tester.tap(find.text(Texts.flagged));
    await tester.pump(const Duration(seconds: 1));
    expect(names(tester), ['Horizon Bank']);
    await tester.tap(find.text(Texts.all));
    await tester.enterText(find.byType(TextField), 'you');
    await tester.pump(const Duration(seconds: 1));
    expect(names(tester), ['Youssef Samir']);
    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pump();
    expect(find.text(Texts.nothingFound), findsOneWidget);
  });

  testWidgets('a call without a talk says what happened', (tester) async {
    Future<void> check(CallItem item, String text, EdrakIcons icon) async {
      await show(tester, chatsOfThePicture.copyWith(calls: [item]));
      expect(find.text(text), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is EdrakIcon && w.icon == icon),
        findsOneWidget,
        reason: text,
      );
    }

    final at = ago(minute: 5);
    CallItem one(EndReason end, {bool incoming = false}) =>
        call('b', at, incoming: incoming, end: end);
    const out = EdrakIcons.callOut;
    await check(one(EndReason.missed), 'No answer, 9:05 AM', out);
    await check(one(EndReason.cancelled), 'No answer, 9:05 AM', out);
    await check(one(EndReason.busy), 'Busy, 9:05 AM', out);
    await check(one(EndReason.declined), 'Declined, 9:05 AM', out);
    await check(one(EndReason.noticeDeclined), 'Declined, 9:05 AM', out);
    const missed = EdrakIcons.callMissed;
    for (final end in [
      EndReason.missed,
      EndReason.cancelled,
      EndReason.busy,
      EndReason.failed,
    ]) {
      await check(one(end, incoming: true), 'Missed, 9:05 AM', missed);
    }
    await check(
      one(EndReason.declined, incoming: true),
      'Declined, 9:05 AM',
      EdrakIcons.callIn,
    );
    await check(
      call('b', ago(days: 1), end: EndReason.missed),
      'Missed, Yesterday',
      missed,
    );
  });

  testWidgets('somebody blocked or gone cannot be called', (tester) async {
    await show(tester, callsOfThePicture.copyWith(gone: {'b'}));
    final rows = tester.widgetList<CallRow>(find.byType(CallRow));
    expect(
      [
        for (final row in rows)
          if (row.onCall == null) row.person.name,
      ],
      ['Mama'],
    );
  });

  for (final (size, text) in sizes) {
    testWidgets('a tap calls the person at $size, text $text', (tester) async {
      final app = await OpenApp.start(
        tester,
        script: Script.bankScamCall,
        at: '/calls',
        size: size,
        text: text,
      );
      expect(find.text(Texts.noCalls), findsOneWidget);
      await app.answer();
      await app.toTheEnd();
      await app.callIsOver();
      final row = find.byType(CallRow);
      expect(row, findsOneWidget);
      expect(app.data.calls.single.warned, isTrue);
      expect(find.textContaining('Warned, '), findsOneWidget);
      await app.tap(row);
      expect(find.byType(CallScreen), findsOneWidget);
      await app.acceptNotice();
      await app.tap(find.bySemanticsLabel(Texts.endCall));
      await app.callIsOver();
      expect(find.byType(CallsPage), findsOneWidget);
      await app.close();
    });
  }
}
