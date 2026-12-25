import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/current_call.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/widgets/status_chip.dart';
import 'package:edrak/features/call/call_bar.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/call/call_time.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';

import '../picture_data.dart';
import '../still_store.dart';
import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

void main() {
  for (final (size, text) in sizes) {
    testWidgets('I call, and every button works at $size, text $text', (
      tester,
    ) async {
      final app = await openChat(
        tester,
        Script.normalChat,
        size: size,
        text: text,
      );
      await app.toTheEnd();
      await app.tap(find.bySemanticsLabel(Texts.call));
      expect(find.byType(CallScreen), findsOneWidget);
      expect(find.text(Texts.ringing), findsOneWidget);
      expect(find.byType(EdrakStatusChip), findsNothing);
      await app.until(() => app.data.call!.state == CallState.connecting);
      await app.wait(const Duration(milliseconds: 200));
      expect(find.text(Texts.connecting), findsOneWidget);
      await app.until(() => app.data.call!.state == CallState.connected);
      await app.wait(const Duration(seconds: 3));
      expect(find.text(Texts.protected), findsOneWidget);
      expect(find.text('00:03'), findsOneWidget);

      await app.tap(find.bySemanticsLabel(Texts.speaker));
      expect(app.data.call!.speaker, isTrue);
      await app.tap(find.bySemanticsLabel(Texts.mute));
      expect(app.data.call!.muted, isTrue);

      await app.tap(find.bySemanticsLabel(Texts.backToChat));
      expect(find.byType(CallScreen), findsNothing);
      expect(find.byType(ChatScreen), findsOneWidget);
      await app.tap(find.byType(CallBar));
      expect(find.byType(CallScreen), findsOneWidget);

      await app.tap(find.bySemanticsLabel(Texts.endCall));
      expect(find.text(Texts.callEnded), findsOneWidget);
      await app.wait(const Duration(seconds: 2));
      expect(find.byType(CallScreen), findsNothing);
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.text(Texts.backToCall), findsNothing);
      expect(app.data.calls.single.endReason, EndReason.hungUp);
      await app.close();
    });

    testWidgets('a call opens and leaves by itself at $size, text $text', (
      tester,
    ) async {
      final app = await OpenApp.start(
        tester,
        script: Script.bankScamCall,
        size: size,
        text: text,
      );
      await app.until(() => find.byType(CallScreen).evaluate().isNotEmpty);
      await app.until(() => app.data.call!.state == CallState.connected);
      await app.wait();
      // From the list the arrow opens the chat, and back from there is the list with the bar.
      await app.tap(find.bySemanticsLabel(Texts.backToChat));
      expect(find.byType(ChatScreen), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back));
      expect(find.byType(ChatsPage), findsOneWidget);
      await app.tap(find.text(Texts.backToCall));
      expect(find.byType(CallScreen), findsOneWidget);
      await app.toTheEnd();
      await app.wait(const Duration(seconds: 4));
      expect(find.byType(CallScreen), findsNothing);
      expect(find.byType(ChatsPage), findsOneWidget);
      await app.close();
    });
  }

  testWidgets('a call that nobody checks says so', (tester) async {
    final app = await openChat(tester, Script.notChecking);
    await app.until(() => app.data.call?.state == CallState.connected);
    await app.wait();
    expect(find.text(Texts.notChecked), findsWidgets);
    expect(find.text(Texts.protected), findsNothing);
    await app.tap(find.bySemanticsLabel(Texts.endCall));
    await app.toTheEnd();
    await app.wait(const Duration(seconds: 4));
    await app.close();
  });

  testWidgets('ending a call before it rings stops it on the server too', (
    tester,
  ) async {
    final app = await openChat(tester, Script.normalChat);
    await app.toTheEnd();
    final store = app.container.read(storeProvider.notifier);
    store.startCall(idOf(Script.normalChat)).ignore();
    await tester.pump(const Duration(milliseconds: 20));
    store.endCall();
    await app.wait(const Duration(seconds: 6));
    expect(app.data.call, isNull);
    expect(app.data.calls.single.endReason, EndReason.cancelled);
    await app.close();
  });

  testWidgets('without a connection a call says why it does not start', (
    tester,
  ) async {
    final app = await openChat(tester, Script.offline);
    await app.until(() => !app.data.online);
    await app.tap(find.bySemanticsLabel(Texts.call));
    expect(find.text(Texts.noConnection), findsOneWidget);
    await app.wait(const Duration(seconds: 2));
    expect(find.byType(CallScreen), findsNothing);
    await app.toTheEnd();
    await app.close();
  });

  testWidgets('a call that ended during a break also ends on the server', (
    tester,
  ) async {
    final app = await openChat(tester, Script.offline);
    // The script has two breaks. This call starts between them.
    await app.until(() => !app.data.online);
    await app.until(() => app.data.online);
    await app.tap(find.bySemanticsLabel(Texts.call));
    await app.until(() => !app.data.online);
    await app.tap(find.bySemanticsLabel(Texts.endCall));
    await app.callIsOver();
    expect(app.data.online, isFalse);
    expect(app.data.calls, isEmpty);
    await app.until(() => app.data.online);
    await app.wait(const Duration(seconds: 2));
    expect(app.data.calls, hasLength(1));
    expect(find.byType(CallScreen), findsNothing);
    await app.toTheEnd();
    await app.close();
  });

  test('"Protected" only when a real model checks this call now (R10)', () {
    EdrakCallStatus status({
      PartState calls = PartState.on,
      bool checked = true,
      bool online = true,
    }) {
      final data = callOfThePicture(
        calls: calls,
        change: (call) => call.copyWith(checked: checked),
      ).copyWith(online: online);
      return callStatusOf(data, data.call!);
    }

    expect(status(), EdrakCallStatus.protected);
    expect(status(calls: PartState.basic), EdrakCallStatus.notChecked);
    expect(status(calls: PartState.off), EdrakCallStatus.notChecked);
    expect(status(checked: false), EdrakCallStatus.notChecked);
    expect(status(online: false), EdrakCallStatus.notChecked);
  });

  test('what stands on the page when nobody talks', () {
    String? line(
      CallState state, {
      EndReason? end,
      bool incoming = false,
      String? id = 'c',
      DateTime? connectedAt,
    }) => callLineOf(
      CurrentCall(
        number: 1,
        callId: id,
        conversationId: 'x',
        incoming: incoming,
        state: state,
        endReason: end,
        connectedAt: connectedAt,
      ),
    );
    expect(line(CallState.ringing, id: null), Texts.calling);
    expect(line(CallState.ringing), Texts.ringing);
    expect(line(CallState.answered), Texts.connecting);
    expect(line(CallState.connected), isNull);
    const end = CallState.ended;
    expect(line(end, end: EndReason.busy), Texts.busy);
    expect(line(end, end: EndReason.missed), Texts.noAnswer);
    expect(line(end, end: EndReason.declined), Texts.declined);
    expect(line(end, end: EndReason.hungUp), Texts.callEnded);
    expect(line(end, end: EndReason.missed, incoming: true), Texts.callEnded);
    expect(
      line(end, end: EndReason.declined, connectedAt: pictureTime),
      Texts.callEnded,
    );
  });

  test('the length of a call', () {
    expect(callLength(const Duration(seconds: 72)), '01:12');
    expect(callLength(const Duration(seconds: 3672)), '1:01:12');
    expect(callLength(const Duration(seconds: -3)), '00:00');
  });
}
