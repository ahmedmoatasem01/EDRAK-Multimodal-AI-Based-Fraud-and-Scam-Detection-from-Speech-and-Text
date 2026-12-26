import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/design/widgets/chat_box.dart';
import 'package:edrak/design/widgets/hold_button.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/design/widgets/warning_card.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/profile/blocked_page.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:material_ui/material_ui.dart';

import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

/// There is a connection, but the server says no to every block and unblock.
class _SaysNo extends FakeBackend {
  _SaysNo(super.script, {super.now});

  BackendException no = const BackendException('not_found');

  /// The first block works, so that there is somebody to unblock.
  bool blocks = false;

  @override
  Future<void> block(String accountId, [Block fromWarning = const Block()]) =>
      blocks ? super.block(accountId, fromWarning) : Future.error(no);

  @override
  Future<void> unblock(String accountId) => Future.error(no);
}

void main() {
  final id = idOf(Script.bankScamChat);

  Future<OpenApp> warned(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
  }) async {
    final app = await openChat(
      tester,
      Script.bankScamChat,
      size: size,
      text: text,
    );
    await app.until(() => app.data.chats[id]!.warned);
    await app.wait();
    return app;
  }

  for (final (size, text) in sizes) {
    testWidgets('a code goes out only after a hold at $size, text $text', (
      tester,
    ) async {
      final app = await warned(tester, size: size, text: text);
      List<ChatLine> mine() => [
        for (final line in app.data.chats[id]!.lines)
          if (line.mine && line.text == '48 29-13') line,
      ];
      await tester.enterText(find.byType(TextField), 'Hello');
      await app.wait();
      expect(find.byType(EdrakHoldButton), findsNothing);

      await tester.enterText(find.byType(TextField), '48 29-13');
      await app.wait();
      expect(find.text(Texts.looksLikeCode), findsOneWidget);
      final button = find.byType(EdrakHoldButton);
      await app.tap(button);
      expect(mine(), isEmpty, reason: 'a tap is not enough');

      final short = await tester.startGesture(tester.getCenter(button));
      await app.wait(const Duration(milliseconds: 1300));
      await short.up();
      await app.wait();
      expect(mine(), isEmpty, reason: 'released too early');

      final hold = await tester.startGesture(tester.getCenter(button));
      await app.wait(const Duration(milliseconds: 1700));
      await hold.up();
      await app.wait();
      expect(mine(), hasLength(1));
      expect(find.text(Texts.looksLikeCode), findsNothing);
      await app.toTheEnd();
      await app.close();
    });

    testWidgets('block, undo and unblock at $size, text $text', (tester) async {
      final app = await warned(tester, size: size, text: text);
      final accountId = app.data.chats[id]!.accountId!;
      bool blocked() => app.data.people[accountId]!.blocked;
      final name = app.data.personOf(app.data.chats[id]!)!.name;

      await app.tap(find.text(Texts.block));
      expect(blocked(), isTrue);
      expect(find.byType(EdrakWarningCard), findsNothing);
      expect(find.byType(EdrakChatBox), findsNothing);
      expect(find.text(Texts.blocked(name)), findsOneWidget);
      await app.tap(find.text(Texts.undo));
      expect(blocked(), isFalse);
      expect(find.byType(EdrakWarningCard), findsOneWidget);
      expect(find.byType(EdrakChatBox), findsOneWidget);

      await app.tap(find.text(Texts.block));
      await app.wait(const Duration(seconds: 7));
      expect(find.text(Texts.undo), findsNothing);
      expect(find.text(Texts.youBlocked(name)), findsOneWidget);
      expect(
        tester
            .widget<EdrakPress>(
              find.ancestor(
                of: find.bySemanticsLabel(Texts.call),
                matching: find.byType(EdrakPress),
              ),
            )
            .onTap,
        isNull,
        reason: 'nobody calls a person they blocked',
      );
      await app.tap(find.text(Texts.unblock));
      expect(blocked(), isFalse);
      expect(find.byType(EdrakChatBox), findsOneWidget);
      await app.toTheEnd();
      await app.close();
    });
  }

  testWidgets('without a connection a block does not pretend', (tester) async {
    final app = await openChat(tester, Script.offline);
    await app.until(() => !app.data.online);
    final person = app.data.personOf(app.data.chats[idOf(Script.offline)]!)!;
    final answer = expectLater(
      app.container.read(storeProvider.notifier).block(person.accountId),
      throwsA(isA<OfflineException>()),
    );
    await app.wait();
    await answer;
    expect(app.data.people[person.accountId]!.blocked, isFalse);
    await app.toTheEnd();
    await app.close();
  });

  testWidgets('when the server says no, nobody reads "No connection"', (
    tester,
  ) async {
    final backend = _SaysNo(Script.normalChat, now: tester.binding.clock.now);
    final app = await OpenApp.start(tester, backend: backend);
    await app.toTheEnd();
    final person = app.data.people.values.firstWhere(
      (one) => one.conversationId != null,
    );
    bool blocked() => app.data.people[person.accountId]!.blocked;
    void says(String text) {
      expect(find.text(text), findsOneWidget);
      expect(find.text(Texts.noConnection), findsNothing);
    }

    final router = GoRouter.of(tester.element(find.byType(ChatsPage)));
    // In the chat.
    router.push(Routes.chat(person.conversationId!)).ignore();
    await app.wait();
    await app.tap(find.bySemanticsLabel(Texts.more));
    await app.tap(find.text(Texts.block).last);
    await app.wait();
    says(Texts.wentWrong);
    expect(find.text(Texts.undo), findsNothing);
    expect(blocked(), isFalse);
    await app.tap(find.text(Texts.ok));
    expect(find.text(Texts.wentWrong), findsNothing);

    // On the page of the person.
    router.push(Routes.person(person.accountId)).ignore();
    await app.wait();
    backend.no = const BackendException(
      'too_many_tries',
      retryAfter: Duration(minutes: 3),
    );
    await app.tap(find.text(Texts.block));
    says(Texts.tooManyTries(3));
    expect(blocked(), isFalse);

    // On the page of the blocked people.
    backend
      ..blocks = true
      ..no = const BackendException('not_found');
    await app.tap(find.text(Texts.block));
    expect(blocked(), isTrue);
    router.push(Routes.blocked).ignore();
    await app.wait();
    await app.tap(
      find.descendant(
        of: find.byType(BlockedPage),
        matching: find.text(Texts.unblock),
      ),
    );
    says(Texts.wentWrong);
    expect(blocked(), isTrue);
    await app.close();
  });

  testWidgets('blocked at HELP NOW, the steps stay', (tester) async {
    final app = await warned(tester);
    await app.tap(find.text(Texts.shared));
    await app.tap(find.bySemanticsLabel(Texts.close));
    await app.until(() => app.data.chats[id]!.level == Level.helpNow);
    final accountId = app.data.chats[id]!.accountId!;
    app.container.read(storeProvider.notifier).block(accountId).ignore();
    await app.wait();
    expect(find.text('You shared your code'), findsOneWidget);
    expect(find.text(Texts.unblock), findsOneWidget);
    await app.toTheEnd();
    await app.close();
  });
}
