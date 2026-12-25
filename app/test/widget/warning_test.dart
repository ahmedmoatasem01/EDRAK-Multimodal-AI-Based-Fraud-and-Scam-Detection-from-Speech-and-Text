import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/widgets/bubble.dart';
import 'package:edrak/design/widgets/pills.dart';
import 'package:edrak/design/widgets/warning_card.dart';
import 'package:edrak/features/chat/chat_entries.dart';
import 'package:edrak/features/chat/chat_line_view.dart';
import 'package:edrak/features/protection/warning_place.dart';
import 'package:edrak/features/gallery/later_screen.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../picture_data.dart';
import '../still_store.dart';
import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

void main() {
  for (final (size, text) in sizes) {
    testWidgets('the warning and all its buttons at $size, text $text', (
      tester,
    ) async {
      final app = await openChat(
        tester,
        Script.bankScamChat,
        size: size,
        text: text,
      );
      final id = idOf(Script.bankScamChat);
      Chat chat() => app.data.chats[id]!;
      await app.until(
        () => find.byType(EdrakCautionPill).evaluate().isNotEmpty,
      );
      await app.until(() => chat().warned);
      await app.wait();
      expect(find.text(Texts.notVerified), findsOneWidget);
      expect(find.byType(EdrakWarningCard), findsOneWidget);
      expect(find.text("Don't share the code"), findsOneWidget);
      expect(
        tester
            .widgetList<EdrakBubble>(find.byType(EdrakBubble))
            .where((bubble) => bubble.marks.isNotEmpty),
        isNotEmpty,
      );

      // The keyboard leaves half of the page.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await app.wait();
      await tester.ensureVisible(find.text(Texts.block));
      expect(find.text(Texts.block).hitTestable(), findsOneWidget);
      tester.view.resetViewInsets();
      await app.wait();

      await app.tap(find.text(Texts.block));
      expect(find.byType(LaterScreen), findsOneWidget);
      await app.tap(find.text('Back'));
      await app.tap(find.text("Don't share the code"));
      expect(find.byType(LaterScreen), findsOneWidget);
      await app.tap(find.text('Back'));

      await app.tap(find.bySemanticsLabel(Texts.hideWarning));
      expect(find.byType(EdrakWarningCard), findsNothing);
      expect(find.text('Asked for your code'), findsOneWidget);
      await app.tap(find.text(Texts.show));
      expect(find.byType(EdrakWarningCard), findsOneWidget);

      await app.tap(find.text(Texts.shared));
      expect(find.byType(LaterScreen), findsOneWidget);
      await app.tap(find.text('Back'));
      await app.until(() => chat().level == Level.helpNow);
      await app.wait();
      expect(find.byType(EdrakWarningCard), findsNothing);
      expect(find.text('You shared your code'), findsOneWidget);
      await app.tap(find.text(Texts.show));
      expect(find.byType(LaterScreen), findsOneWidget);
      await app.tap(find.text('Back'));

      await app.toTheEnd();
      await app.close();
    });
  }

  testWidgets('the phone tells the server what happened to a warning', (
    tester,
  ) async {
    final store = _Store(warnedChat());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWith(() => store)],
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Consumer(
            builder: (context, ref, _) => WarningPlace(
              chat: ref.watch(storeProvider).chats['chat-bank']!,
              onBlock: () {},
              onHelp: () {},
              onDetails: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(store.feedbacks, [(FeedbackKind.displayed, 's1')]);
    await tester.tap(find.bySemanticsLabel(Texts.hideWarning));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Texts.show));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Texts.shared));
    expect(store.feedbacks.skip(1), [
      (FeedbackKind.dismiss, 's1'),
      (FeedbackKind.displayed, 's1'),
      (FeedbackKind.alreadyDidIt, 's1'),
    ]);
  });

  test('a caution stands once, under the message it came with', () {
    Decision caution(String event) => warning(
      level: Level.caution,
      template: 'caution:known_contact',
      event: event,
    );
    Chat chat(Map<String, Decision> facts, {Decision? current}) => Chat(
      'c',
      lines: [for (var i = 1; i < 5; i++) line(i, ago(minute: i), 'text $i')],
      facts: facts,
      current: current,
    );
    List<String> keys(Chat chat) => [
      for (final entry in entriesOf(chat).skip(1)) entry.key,
    ];
    expect(
      keys(
        chat({
          'e1': caution('e1'),
          'e2': caution('e2'),
          'e3': warning(event: 'e3'),
          'e4': caution('e4'),
        }),
      ),
      [
        'line e1',
        'caution card-e1',
        'line e2',
        'line e3',
        'line e4',
        'caution card-e4',
      ],
    );
    expect(
      keys(
        chat({
          'e4': warning(event: 'e4', level: Level.safe),
        }, current: caution('later')),
      ).last,
      'caution card-later',
      reason: 'a caution that came by time',
    );
  });

  test('marked seconds become bars', () {
    expect(markedBars(const [], 14), isNull);
    expect(markedBars(const [Mark(eventId: 'e', fromS: 4.5, toS: 8.2)], 14), (
      7,
      13,
    ));
    expect(markedBars(const [Mark(eventId: 'e', fromS: 99, toS: 100)], 14), (
      21,
      22,
    ), reason: 'wrong seconds never leave the note');
  });

  testWidgets('no link in a message can be opened', (tester) async {
    final app = await openChat(tester, Script.lookAlikeLink);
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    await app.until(() => app.data.chats[idOf(Script.lookAlikeLink)]!.warned);
    await app.wait();
    await tester.tap(find.byType(EdrakBubble).first);
    await app.wait();
    expect(calls.where((call) => call.contains('Url')), isEmpty);
    await app.toTheEnd();
    await app.close();
  });
}

/// Also hides and shows, but sends nothing.
class _Store extends StillStore {
  _Store(super.data);
}
