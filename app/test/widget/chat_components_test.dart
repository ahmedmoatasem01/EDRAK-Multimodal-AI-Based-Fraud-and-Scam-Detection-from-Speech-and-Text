import 'package:edrak/design/motion.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/bubble.dart';
import 'package:edrak/design/widgets/chat_box.dart';
import 'package:edrak/design/widgets/hold_button.dart';
import 'package:edrak/design/widgets/listening_bars.dart';
import 'package:edrak/design/widgets/marked_text.dart';
import 'package:edrak/design/widgets/ring.dart';
import 'package:edrak/design/widgets/voice_bubble.dart';
import 'package:edrak/design/widgets/warning_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'host.dart';

void main() {
  group('marked words', () {
    const style = EdrakType.body400;
    List<String> parts(String text, List<TextRange> marks) => [
      for (final span in markedSpan(text, marks, style: style).children!)
        if ((span as TextSpan).text!.isNotEmpty)
          span.style == null ? span.text! : '[${span.text}]',
    ];

    test('are cut out of the text in any order', () {
      expect(
        parts('Send me the code now', const [
          TextRange(start: 17, end: 20),
          TextRange(start: 12, end: 16),
        ]),
        ['Send me the ', '[code]', ' ', '[now]'],
      );
    });

    test('that do not fit the text are left out, and nothing is lost', () {
      expect(
        parts('code', const [
          TextRange(start: 2, end: 9),
          TextRange(start: 0, end: 0),
          TextRange.empty,
        ]),
        ['code'],
      );
      expect(
        parts('the code', const [
          TextRange(start: 0, end: 5),
          TextRange(start: 4, end: 8),
        ]),
        ['[the c]', 'ode'],
      );
    });
  });

  test('the direction comes from the first letter', () {
    expect(directionOf('ابعتلي الكود'), TextDirection.rtl);
    expect(directionOf('Send me الكود'), TextDirection.ltr);
    expect(directionOf('123 الكود'), TextDirection.rtl);
    expect(directionOf('123'), TextDirection.ltr);
    expect(directionOf(''), TextDirection.ltr);
  });

  testWidgets('a bubble says how the message is doing', (tester) async {
    final handle = tester.ensureSemantics();
    var retries = 0;
    for (final (state, text) in [
      (EdrakMessageState.sending, 'Sending'),
      (EdrakMessageState.failed, 'Not sent. Try again'),
    ]) {
      await tester.pumpWidget(
        host(
          EdrakBubble(
            'Hi',
            time: '9:39',
            mine: true,
            state: state,
            onRetry: () => retries++,
          ),
        ),
      );
      expect(find.text(text), findsOneWidget);
    }
    await tester.tap(find.text('Not sent. Try again'));
    expect(retries, 1);
    for (final (state, label) in [
      (EdrakMessageState.sent, 'Sent'),
      (EdrakMessageState.read, 'Read'),
    ]) {
      await tester.pumpWidget(
        host(EdrakBubble('Hi', time: '9:39', mine: true, state: state)),
      );
      expect(find.bySemanticsLabel(RegExp(label)), findsOneWidget);
    }
    handle.dispose();
  });

  testWidgets('a voice note cannot be played during a call', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      host(
        const EdrakVoiceBubble(bars: [1, .5], duration: '0:14', onPlay: null),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Play voice note')),
      isSemantics(isButton: true, isEnabled: false),
    );
    expect(find.byType(EdrakRepeat), findsNothing);
    handle.dispose();
  });

  group('the warning card', () {
    Widget card(void Function(String) did) => EdrakWarningCard(
      title: "Don't share the code",
      line: 'No bank ever asks for it.',
      first: 'Block',
      second: 'I shared it',
      onFirst: () => did('first'),
      onSecond: () => did('second'),
      onHide: () => did('hide'),
      onDetails: () => did('details'),
    );

    testWidgets('has two buttons, the cross and the details', (tester) async {
      final handle = tester.ensureSemantics();
      final done = <String>[];
      await tester.pumpWidget(host(card(done.add)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Block'));
      await tester.tap(find.text('I shared it'));
      await tester.tap(find.bySemanticsLabel('Hide warning'));
      await tester.tap(find.text('No bank ever asks for it.'));
      expect(done, ['first', 'second', 'hide', 'details']);
      handle.dispose();
    });

    testWidgets('its ring opens twice and then stands still', (tester) async {
      BoxShadow? ring() {
        final box = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byType(EdrakRing),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        return (box.decoration as BoxDecoration).boxShadow!.firstOrNull;
      }

      await tester.pumpWidget(host(card((_) {})));
      expect(ring(), isNull);
      await tester.pump();
      await tester.pump(EdrakMotions.cardIn.duration);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(ring(), isNotNull);
      final all = EdrakMotions.warningRing.duration * 2;
      await tester.pump(all);
      await tester.pump(all);
      expect(ring(), isNull);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('shows no ring with less motion', (tester) async {
      await tester.pumpWidget(host(card((_) {}), less: true));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('the hold button', () {
    testWidgets('sends after 1.5 seconds, once', (tester) async {
      var sent = 0;
      await tester.pumpWidget(host(EdrakHoldButton(onHeld: () => sent++)));
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(EdrakHoldButton)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1450));
      expect(sent, 0);
      await tester.pump(const Duration(milliseconds: 100));
      expect(sent, 1);
      await tester.pump(const Duration(seconds: 3));
      await finger.up();
      await tester.pumpAndSettle();
      expect(sent, 1);
    });

    testWidgets('sends nothing after a tap or a short hold', (tester) async {
      var sent = 0;
      await tester.pumpWidget(host(EdrakHoldButton(onHeld: () => sent++)));
      final button = find.byType(EdrakHoldButton);
      await tester.tap(button);
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        final finger = await tester.startGesture(tester.getCenter(button));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1200));
        await finger.up();
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(sent, 0);
    });

    testWidgets('sends nothing when the finger slides away', (tester) async {
      var sent = 0;
      await tester.pumpWidget(host(EdrakHoldButton(onHeld: () => sent++)));
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(EdrakHoldButton)),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await finger.moveBy(const Offset(0, -200));
      await tester.pump(const Duration(seconds: 2));
      expect(sent, 0);
      await finger.up();
      await tester.pumpAndSettle();
    });

    testWidgets('works with a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      var sent = 0;
      await tester.pumpWidget(host(EdrakHoldButton(onHeld: () => sent++)));
      final node = tester.getSemantics(
        find.bySemanticsLabel('Send. Hold for 1.5 seconds to send a code'),
      );
      expect(node, isSemantics(isButton: true, hasLongPressAction: true));
      tester.semantics.longPress(find.semantics.byLabel(RegExp('Hold for')));
      expect(sent, 1);
      handle.dispose();
    });
  });

  testWidgets('the chat box changes its button', (tester) async {
    final handle = tester.ensureSemantics();
    final text = EdrakMessageController();
    addTearDown(text.dispose);
    final done = <String>[];
    Widget box({bool code = false}) => host(
      EdrakChatBox(
        controller: text,
        holdToSend: code,
        onSend: () => done.add('send'),
        onRecord: () => done.add('record'),
      ),
    );
    await tester.pumpWidget(box());
    await tester.tap(find.bySemanticsLabel('Record a voice note'));
    await tester.enterText(find.byType(TextField), 'See you');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    expect(done, ['record', 'send']);

    await tester.enterText(find.byType(TextField), '482913');
    text.marks = const [TextRange(start: 0, end: 6)];
    await tester.pumpWidget(box(code: true));
    expect(find.text('Looks like a code. Hold to send.'), findsOneWidget);
    await tester.tap(find.byType(EdrakHoldButton));
    await tester.pumpAndSettle();
    expect(done, ['record', 'send']);

    // Only spaces are not a message.
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pumpWidget(box());
    expect(find.bySemanticsLabel('Record a voice note'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a long message grows up to five lines', (tester) async {
    final text = EdrakMessageController(text: 'word ' * 200);
    addTearDown(text.dispose);
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 326,
          child: EdrakChatBox(controller: text, onSend: () {}, onRecord: null),
        ),
      ),
    );
    final height = tester.getSize(find.byType(EdrakChatBox)).height;
    expect(height, greaterThan(EdrakTouch.minTarget));
    expect(height, lessThan(150));
  });
}
