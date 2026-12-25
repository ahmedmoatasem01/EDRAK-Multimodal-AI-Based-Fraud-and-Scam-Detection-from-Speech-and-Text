import 'dart:async';

import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/help/bank_number.dart';
import 'package:edrak/features/help/help_screen.dart';
import 'package:edrak/features/shield/shield_page.dart';
import 'package:edrak/features/system/system_page.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/platform/push_taps.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../still_store.dart';
import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

class _Pushes implements PushTaps {
  _Pushes([this.start]);

  final String? start;
  final taps = StreamController<String>.broadcast();

  @override
  Future<String?> first() async => start;

  @override
  Stream<String> get later => taps.stream;
}

void main() {
  const titles = {
    SignedOutWhy.otherPhone: Texts.otherPhone,
    SignedOutWhy.suspended: Texts.suspended,
    SignedOutWhy.deleted: Texts.yourAccountDeleted,
    SignedOutWhy.expired: Texts.signInAgain,
  };

  for (final (size, text) in sizes) {
    testWidgets('signed out from outside at $size, text $text', (tester) async {
      final app = await openChat(
        tester,
        Script.normalChat,
        size: size,
        text: text,
      );
      for (final MapEntry(key: why, value: title) in titles.entries) {
        app.backend.endSession(why);
        await app.wait(const Duration(seconds: 2));
        expect(find.byType(SignedOutPage), findsOneWidget);
        expect(find.text(title), findsOneWidget);
        expect(
          find.text(Texts.otherPhoneNotYou),
          why == SignedOutWhy.otherPhone ? findsOneWidget : findsNothing,
        );
        expect(find.byType(ChatScreen), findsNothing);
        expect(app.data.chats, isEmpty);
        await app.tap(find.text(Texts.ok));
        expect(find.byType(WelcomeScreen), findsOneWidget);
        // It does not come back, and the next sign-in works.
        await app.wait(const Duration(seconds: 5));
        expect(find.byType(WelcomeScreen), findsOneWidget);
        await app.tap(find.text(Texts.continueWithGoogle));
        await app.until(() => app.data.chats.isNotEmpty);
        await app.wait();
        expect(find.byType(ChatsPage), findsOneWidget);
      }
      await app.close();
    });
  }

  for (final why in SignedOutWhy.values) {
    testWidgets('${why.name}: what stays on this phone', (tester) async {
      final phone = MemoryPhone({
        'permissions_seen': '1',
        bankNumberKey: '19000',
      });
      final app = await OpenApp.start(tester, phone: phone);
      await app.wait(const Duration(seconds: 2));
      app.backend.endSession(why);
      await app.wait(const Duration(seconds: 2));
      expect(
        phone.values.containsKey(bankNumberKey),
        why == SignedOutWhy.suspended || why == SignedOutWhy.expired,
      );
      await app.close();
    });
  }

  testWidgets('before the sign-in nothing connects', (tester) async {
    final app = await OpenApp.start(tester, at: Routes.welcome);
    await app.wait(const Duration(seconds: 5));
    await app.tap(find.text(Texts.useEmail));
    await app.wait(const Duration(seconds: 5));
    expect(app.backend.online.value, isFalse);
    await app.close();
  });

  testWidgets('signed out during a call', (tester) async {
    final app = await OpenApp.start(tester, script: Script.bankScamCall);
    await app.answer();
    app.backend.endSession(SignedOutWhy.otherPhone);
    await app.wait(const Duration(seconds: 3));
    expect(find.byType(CallScreen), findsNothing);
    expect(find.byType(SignedOutPage), findsOneWidget);
    expect(app.data.call, isNull);
    await app.close();
  });

  for (final (size, text) in sizes) {
    testWidgets('an app that is too old at $size, text $text', (tester) async {
      final app = await openChat(
        tester,
        Script.normalChat,
        size: size,
        text: text,
      );
      await app.toTheEnd();
      Future<void> connectAgain() async {
        app.backend.breakFor(const Duration(seconds: 2));
        await app.wait(const Duration(seconds: 5));
      }

      app.backend.minAppVersion = '0.2.0';
      await connectAgain();
      expect(find.byType(UpdatePage), findsOneWidget);
      expect(find.text(Texts.updateNeeded), findsOneWidget);
      // The server takes it again.
      app.backend.minAppVersion = '0.1.0';
      await connectAgain();
      expect(find.byType(UpdatePage), findsNothing);
      expect(find.byType(ChatsPage), findsOneWidget);
      await app.close();
    });
  }

  testWidgets('the update waits for the end of Help now', (tester) async {
    final app = await openChat(tester, Script.bankScamChat);
    final id = idOf(Script.bankScamChat);
    await app.until(() => app.data.chats[id]!.warned);
    await app.wait();
    await app.tap(find.text(Texts.shared));
    await app.until(() => find.byType(HelpScreen).evaluate().isNotEmpty);
    await app.wait();
    app.backend
      ..minAppVersion = '0.2.0'
      ..breakFor(const Duration(seconds: 2));
    await app.wait(const Duration(seconds: 5));
    expect(find.byType(HelpScreen), findsOneWidget);
    await app.tap(find.bySemanticsLabel(Texts.close));
    expect(find.byType(UpdatePage), findsOneWidget);
    await app.close();
  });

  testWidgets('the update waits for the end of a call', (tester) async {
    final app = await OpenApp.start(tester, script: Script.bankScamCall);
    await app.answer();
    app.backend
      ..minAppVersion = '0.2.0'
      ..breakFor(const Duration(seconds: 2));
    await app.wait(const Duration(seconds: 5));
    expect(find.byType(CallScreen), findsOneWidget);
    await app.tap(find.bySemanticsLabel(Texts.endCall));
    await app.callIsOver();
    expect(find.byType(UpdatePage), findsOneWidget);
    await app.close();
  });

  testWidgets('a tapped push opens its chat, with the list under it', (
    tester,
  ) async {
    final pushes = _Pushes();
    final app = await OpenApp.start(tester, pushes: pushes);
    await app.toTheEnd();
    final chats = app.data.chats.keys.toList();
    expect(chats.length, greaterThan(1));
    ChatScreen open() => tester.widget(find.byType(ChatScreen));

    // From another tab, from another chat, and from a page over it.
    await app.tap(find.bySemanticsLabel(Texts.shield));
    pushes.taps.add(chats.first);
    await app.wait();
    expect(open().conversationId, chats.first);
    pushes.taps.add(chats.last);
    await app.wait();
    expect(open().conversationId, chats.last);
    await app.tap(find.bySemanticsLabel(Texts.more));
    await app.tap(find.textContaining('Report ').last);
    pushes.taps.add(chats.first);
    await app.wait();
    expect(open().conversationId, chats.first);
    // The same chat again changes nothing.
    pushes.taps.add(chats.first);
    await app.wait();
    await app.tap(find.bySemanticsLabel(Texts.back));
    expect(find.byType(ChatScreen), findsNothing);
    expect(find.byType(ShieldPage), findsNothing);
    expect(find.byType(ChatsPage), findsOneWidget);
    await app.close();
  });

  testWidgets('a push that starts the app waits for the chats', (tester) async {
    // The chat with the two old messages. The server saves a message before its push goes out.
    final id = GoldenConversation(Script.normalChat.history.single).id;
    final app = await OpenApp.start(tester, pushes: _Pushes(id));
    await app.until(() => find.byType(ChatScreen).evaluate().isNotEmpty);
    await app.wait();
    expect(
      tester.widget<ChatScreen>(find.byType(ChatScreen)).conversationId,
      id,
    );
    await app.close();
  });

  testWidgets('an unknown chat opens nothing', (tester) async {
    final pushes = _Pushes();
    final app = await OpenApp.start(tester, pushes: pushes);
    await app.toTheEnd();
    for (final id in ['somebody-else', '../me', '']) {
      pushes.taps.add(id);
      await app.wait();
      expect(find.byType(ChatsPage), findsOneWidget);
      expect(find.byType(ChatScreen), findsNothing);
    }
    await app.close();
  });

  testWidgets('a push does not hide a call that rings', (tester) async {
    final pushes = _Pushes();
    final app = await OpenApp.start(
      tester,
      script: Script.bankScamCall,
      pushes: pushes,
    );
    await app.until(() => app.data.call != null);
    await app.wait();
    final id = app.data.call!.conversationId;
    pushes.taps.add(id);
    await app.wait();
    expect(find.byType(CallScreen), findsOneWidget);
    await app.answer();
    await app.wait();
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(app.data.call!.state, CallState.connected);
    GoRouter.of(tester.element(find.byType(ChatScreen))).go(Routes.chats);
    await app.wait();
    await app.close();
  });
}
