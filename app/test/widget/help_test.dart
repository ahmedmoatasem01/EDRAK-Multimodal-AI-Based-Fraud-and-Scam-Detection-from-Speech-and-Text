import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/widgets/step_row.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/help/bank_number.dart';
import 'package:edrak/features/help/help_screen.dart';
import 'package:edrak/features/help/help_ticks.dart';
import 'package:edrak/features/report/report_page.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../still_store.dart';
import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

void main() {
  Future<void> share(OpenApp app) async {
    await app.until(
      () => app.data.chats[idOf(Script.bankScamChat)]?.warned ?? false,
    );
    await app.wait();
    await app.tap(find.text(Texts.shared));
    await app.toTheEnd();
    await app.wait();
  }

  List<EdrakStepState> steps(WidgetTester tester) => [
    for (final row in tester.widgetList<EdrakStepRow>(
      find.byType(EdrakStepRow),
    ))
      row.state,
  ];

  for (final (size, text) in sizes) {
    testWidgets('every button of Help now at $size, text $text', (
      tester,
    ) async {
      final called = <String>[];
      final phone = MemoryPhone();
      final app = await openChat(
        tester,
        Script.bankScamChat,
        size: size,
        text: text,
        phone: phone,
        dial: (number) async {
          called.add(number);
          return true;
        },
      );
      await share(app);
      expect(find.byType(HelpScreen), findsOneWidget);
      expect(find.text(Texts.doTheseNow), findsOneWidget);
      final count = steps(tester).length;
      expect(find.text(Texts.progress(0, count)), findsOneWidget);

      // No number is saved.
      await app.tap(find.text(Texts.call));
      expect(find.text(Texts.numberOnCard), findsOneWidget);
      expect(called, isEmpty);
      await app.tap(find.text(Texts.ok));
      expect(find.text(Texts.numberOnCard), findsNothing);
      phone.values[bankNumberKey] = '19000';
      await app.tap(find.text(Texts.call));
      expect(called, ['19000']);
      expect(find.text(Texts.numberOnCard), findsNothing);

      await app.tap(find.bySemanticsLabel(Texts.stepDone(1)));
      expect(find.text(Texts.progress(1, count)), findsOneWidget);
      expect(steps(tester).take(2), [
        EdrakStepState.done,
        EdrakStepState.current,
      ]);
      await app.tap(find.bySemanticsLabel(Texts.stepNotDone(1)));
      expect(steps(tester).first, EdrakStepState.current);
      await app.tap(find.bySemanticsLabel(Texts.stepDone(2)));
      expect(steps(tester).take(2), [
        EdrakStepState.current,
        EdrakStepState.done,
      ]);

      await app.tap(find.textContaining('Report '));
      expect(find.byType(ReportPage), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back).last);

      await app.tap(find.bySemanticsLabel(Texts.close));
      expect(find.byType(HelpScreen), findsNothing);
      expect(find.byType(ChatScreen), findsOneWidget);
      // It can be opened again, with its ticks.
      await app.tap(find.text(Texts.show));
      expect(find.byType(HelpScreen), findsOneWidget);
      expect(steps(tester)[1], EdrakStepState.done);
      await app.close();
    });
  }

  testWidgets('a device that cannot call says which number to use', (
    tester,
  ) async {
    final app = await openChat(
      tester,
      Script.bankScamChat,
      phone: MemoryPhone({bankNumberKey: '19000'}),
      dial: (_) async => false,
    );
    await share(app);
    await app.tap(find.text(Texts.call));
    expect(find.text(Texts.numberOnCard), findsOneWidget);
    await app.close();
  });

  testWidgets('the ticks stay on the phone for 48 hours', (tester) async {
    final phone = MemoryPhone();
    Future<OpenApp> open() async {
      final app = await openChat(tester, Script.bankScamChat, phone: phone);
      await share(app);
      return app;
    }

    var app = await open();
    await app.tap(find.bySemanticsLabel(Texts.stepDone(1)));
    // Nothing of the chat is in it.
    expect(phone.values.keys, ['help_ticks']);
    expect(phone.values['help_ticks'], isNot(contains('Horizon')));
    await app.close();
    await tester.pumpWidget(const SizedBox());

    app = await open();
    expect(steps(tester).first, EdrakStepState.done);
    await app.close();
    await tester.pumpWidget(const SizedBox());

    await tester.pump(HelpTicks.holds);
    app = await open();
    expect(steps(tester), isNot(contains(EdrakStepState.done)));
    await app.close();
  });

  testWidgets('damaged ticks do not stop the page', (tester) async {
    final app = await openChat(
      tester,
      Script.bankScamChat,
      phone: MemoryPhone({'help_ticks': '{"half'}),
    );
    await share(app);
    expect(steps(tester), isNot(contains(EdrakStepState.done)));
    await app.tap(find.bySemanticsLabel(Texts.stepDone(1)));
    expect(steps(tester).first, EdrakStepState.done);
    expect(app.data.chats[idOf(Script.bankScamChat)]!.level, Level.helpNow);
    await app.close();
  });
}
