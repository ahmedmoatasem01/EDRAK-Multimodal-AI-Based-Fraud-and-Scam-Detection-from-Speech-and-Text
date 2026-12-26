import 'dart:convert';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/sandbox/test_payment_page.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../still_store.dart';
import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

/// Keeps what the phone sends. The first try does not reach the server.
class _Heard extends FakeBackend {
  _Heard() : super(Script.normalChat);

  final actions = <SandboxAction>[];

  @override
  Future<void> sandboxAction(SandboxAction action) async {
    actions.add(action);
    if (actions.length == 1) throw const OfflineException();
  }
}

void main() {
  Finder field(int number) => find.byType(EditableText).at(number);
  Finder button(String text) => find.widgetWithText(EdrakPillButton, text);

  for (final (size, text) in sizes) {
    testWidgets('the plus, the payment and the code at $size, text $text', (
      tester,
    ) async {
      final phone = MemoryPhone({'permissions_seen': '1'});
      final app = await openChat(
        tester,
        Script.bankScamChat,
        size: size,
        text: text,
        phone: phone,
        pilot: true,
      );
      await app.until(
        () => app.data.chats[idOf(Script.bankScamChat)]?.warned ?? false,
      );
      await app.wait();
      for (final (number, what, value) in [
        (0, Texts.pay, '48151623'),
        (1, Texts.send, '731946'),
      ]) {
        await app.tap(find.bySemanticsLabel(Texts.testPayment));
        expect(find.byType(TestPaymentPage), findsOneWidget);
        expect(find.text(Texts.testNote), findsOneWidget);
        // Nothing to give yet.
        await app.tap(button(what));
        expect(find.text(Texts.thanksSaved), findsNothing);
        await tester.ensureVisible(field(number));
        await tester.enterText(field(number), value);
        await app.wait();
        await app.tap(button(what));
        expect(find.text(Texts.thanksSaved), findsOneWidget);
        await app.tap(find.text(Texts.ok));
        expect(find.byType(ChatScreen), findsOneWidget);
        // Not on the phone, and not in the chat.
        expect(phone.values.toString(), isNot(contains(value)));
        expect([
          for (final chat in app.data.chats.values)
            for (final line in chat.lines) line.text,
        ], isNot(contains(contains(value))));
      }
      await app.tap(find.bySemanticsLabel(Texts.testPayment));
      expect(tester.widget<EditableText>(field(0)).controller.text, isEmpty);
      expect(tester.widget<EditableText>(field(1)).controller.text, isEmpty);
      await app.tap(find.bySemanticsLabel(Texts.back).last);
      expect(find.byType(ChatScreen), findsOneWidget);
      await app.close();
    });
  }

  testWidgets('only the kind is sent, never the value', (tester) async {
    final heard = _Heard();
    addTearDown(heard.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendProvider.overrideWithValue(heard),
          storeProvider.overrideWith(() => StillStore(const StoreData())),
        ],
        child: const MaterialApp(home: TestPaymentPage('chat-1')),
      ),
    );
    // Arabic digits, and longer than allowed.
    await tester.enterText(field(1), '٧٣١٩٤٦٥٥٩٩٩');
    await tester.pump();
    expect(tester.widget<EditableText>(field(1)).controller.text, '73194655');
    await tester.tap(button(Texts.send));
    await tester.pump();
    expect(find.text(Texts.noConnection), findsOneWidget);
    expect(find.text(Texts.thanksSaved), findsNothing);
    await tester.tap(button(Texts.send));
    await tester.pump();
    expect(find.text(Texts.thanksSaved), findsOneWidget);

    expect(heard.actions, hasLength(2));
    // The second try is the same action.
    expect(heard.actions.first.clientId, heard.actions.last.clientId);
    final sent = heard.actions.last.toJson();
    expect(sent.keys, {'client_id', 'conversation_id', 'kind'});
    expect(sent['kind'], SandboxKind.testCode.name.replaceFirst('C', '_c'));
    expect(jsonEncode(sent), isNot(contains('73194655')));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('outside the pilot there is no plus and no page', (tester) async {
    final app = await openChat(tester, Script.normalChat);
    expect(find.bySemanticsLabel(Texts.testPayment), findsNothing);
    GoRouter.of(tester.element(find.byType(ChatScreen)))
        .go(Routes.testPayment(idOf(Script.normalChat)));
    await app.wait();
    expect(find.byType(TestPaymentPage), findsNothing);
    expect(find.byType(ChatsPage), findsOneWidget);
    await app.close();
  });
}
