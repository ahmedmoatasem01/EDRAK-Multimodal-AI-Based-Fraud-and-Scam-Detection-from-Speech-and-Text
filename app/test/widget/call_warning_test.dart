import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/widgets/call_circles.dart';
import 'package:edrak/design/widgets/call_dock.dart';
import 'package:edrak/design/widgets/pills.dart';
import 'package:edrak/design/widgets/warning_card.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/help/help_screen.dart';
import 'package:edrak/features/protection/details_sheet.dart';
import 'package:edrak/features/protection/warning_texts.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../picture_data.dart';
import 'open_app.dart';

void main() {
  Future<OpenApp> inCall(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
  }) async {
    final app = await OpenApp.start(
      tester,
      script: Script.bankScamCall,
      size: size,
      text: text,
    );
    await app.answer();
    return app;
  }

  for (final (size, text) in sizes) {
    testWidgets('the warning and its buttons at $size, text $text', (
      tester,
    ) async {
      final app = await inCall(tester, size: size, text: text);
      expect(find.byType(EdrakWarningCard), findsNothing);
      expect(find.text(Texts.protected), findsOneWidget);
      await app.until(() => app.data.call!.warning != null);
      await app.wait();
      expect(find.byType(EdrakWarningCard), findsOneWidget);
      expect(find.text(Texts.hangUp), findsOneWidget);
      expect(find.text('They want your code.'), findsOneWidget);
      expect(find.text(Texts.flagged), findsOneWidget);
      expect(
        tester.widget<EdrakCallCircles>(find.byType(EdrakCallCircles)).warned,
        isTrue,
      );
      expect(
        tester.widget<EdrakCallDock>(find.byType(EdrakCallDock)).warned,
        isTrue,
      );

      await app.tap(find.bySemanticsLabel(Texts.hideWarning));
      expect(find.byType(EdrakWarningCard), findsNothing);
      // A second request is news, so the card opens again.
      await app.until(() => app.data.call!.warning!.slots.length == 2);
      await app.wait();
      expect(find.byType(EdrakWarningCard), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.hideWarning));
      expect(find.byType(EdrakWarningCard), findsNothing);
      expect(find.byType(EdrakWarningPill), findsOneWidget);
      await app.tap(find.text(Texts.show));
      expect(find.byType(EdrakWarningCard), findsOneWidget);
      await app.tap(find.text(Texts.hangUp));
      expect(find.byType(DetailsSheet), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await app.wait();

      await app.tap(find.text(Texts.shared));
      expect(find.byType(HelpScreen), findsOneWidget);
      await app.until(() => app.data.call!.warning!.level == Level.helpNow);
      await app.tap(find.bySemanticsLabel(Texts.close));
      // Handing it over is news, so the card is back until the person closes it.
      expect(find.byType(EdrakWarningCard), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.hideWarning));
      expect(
        find.text(askOf(app.data.call!.warning!).helpTitle),
        findsOneWidget,
      );
      await app.tap(find.text(Texts.show));
      expect(find.byType(HelpScreen), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.close));

      final end = find.descendant(
        of: find.byType(EdrakCallDock),
        matching: find.bySemanticsLabel(Texts.endCall),
      );
      await app.tap(end);
      await app.callIsOver();
      expect(find.byType(CallScreen), findsNothing);
      expect(app.data.calls.single.warned, isTrue);
      await app.toTheEnd();
      await app.close();
    });
  }

  testWidgets('"End call" in the card ends the call', (tester) async {
    final app = await inCall(tester);
    await app.until(() => app.data.call!.warning != null);
    await app.wait();
    await app.tap(find.text(Texts.endCall));
    expect(app.data.call!.over, isTrue);
    await app.callIsOver();
    await app.toTheEnd();
    await app.close();
  });

  testWidgets('away from the call, a warning opens it again', (tester) async {
    final app = await inCall(tester);
    await app.tap(find.bySemanticsLabel(Texts.backToChat));
    await app.tap(find.bySemanticsLabel(Texts.back));
    expect(find.byType(ChatsPage), findsOneWidget);
    await app.until(() => app.data.call!.warning != null);
    await app.wait();
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.byType(EdrakWarningCard), findsOneWidget);
    await app.toTheEnd();
    await app.callIsOver();
    await app.close();
  });

  testWidgets('with the app not on the screen, the page of the call waits', (
    tester,
  ) async {
    final app = await inCall(tester);
    await app.tap(find.bySemanticsLabel(Texts.backToChat));
    expect(find.byType(ChatScreen), findsOneWidget);
    void goes(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    goes([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    await app.until(() => app.data.call!.warning != null);
    goes([
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await app.wait();
    // Also over the chat of this call: a chat must never lie over the lock of the phone.
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.byType(EdrakWarningCard), findsOneWidget);
    await app.toTheEnd();
    await app.callIsOver();
    await app.close();
  });

  testWidgets('in the chat of the call the chat shows its own card', (
    tester,
  ) async {
    final app = await inCall(tester);
    await app.tap(find.bySemanticsLabel(Texts.backToChat));
    await app.until(() => app.data.call!.warning != null);
    await app.wait();
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text("Don't share the code"), findsOneWidget);
    await app.toTheEnd();
    await app.callIsOver();
    await app.close();
  });

  test('what a call speaks about when things were handed over', () {
    Decision handed(List<HelpItem> items) => warning(
      level: Level.helpNow,
      template: 'help_now:handed_over',
      facts: const {
        'objects': ['NATIONAL_ID'],
      },
      help: items.isEmpty
          ? null
          : Help(template: 'help_now:steps', items: items),
    );
    expect(askOf(handed(const [])), Ask.nationalId);
    expect(
      askOf(
        handed(const [
          HelpItem(
            action: RiskyAction.discloseSecret,
            objectType: ObjectType.otp,
          ),
        ]),
      ),
      Ask.otp,
    );
    expect(askOf(warning()), Ask.otp);
  });
}
