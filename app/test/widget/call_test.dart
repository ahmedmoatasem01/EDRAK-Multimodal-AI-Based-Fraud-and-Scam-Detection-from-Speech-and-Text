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
import 'package:edrak/features/shell/shell_screen.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../call_phone.dart';
import '../picture_data.dart';
import '../still_store.dart';
import 'chat_test.dart' show idOf, openChat;
import 'open_app.dart';

void main() {
  testWidgets('nervous taps on "Answer" do not skip the notice or hang up', (
    tester,
  ) async {
    final app = await OpenApp.start(tester, script: Script.bankScamCall);
    await app.until(
      () => find.bySemanticsLabel(Texts.answer).evaluate().isNotEmpty,
    );
    await app.wait();
    final place = tester.getCenter(find.bySemanticsLabel(Texts.answer));
    for (var i = 0; i < 4; i++) {
      await tester.tapAt(place);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await app.wait();
    expect(find.text(Texts.accept), findsOneWidget);
    expect(app.data.call!.noticeOpen, isTrue);
    await app.acceptNotice();
    await app.until(() => app.data.call!.state == CallState.connected);
    await app.close();
  });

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
      // Nobody rings before the notice is accepted.
      expect(find.text(Texts.noticeChecked), findsOneWidget);
      expect(app.data.call!.callId, isNull);
      await app.tap(find.text(Texts.decline));
      expect(find.byType(CallScreen), findsNothing);
      expect(app.data.call, isNull);
      await app.tap(find.bySemanticsLabel(Texts.call));
      await app.tap(find.bySemanticsLabel(Texts.backToChat));
      expect(find.byType(CallScreen), findsNothing);
      expect(app.data.call, isNull);
      expect(app.data.calls, isEmpty);

      await app.tap(find.bySemanticsLabel(Texts.call));
      await app.tap(find.text(Texts.accept));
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
      await app.wait();
      expect(find.text(Texts.ringing), findsOneWidget);
      expect(find.text(Texts.noticeChecked), findsOneWidget);
      expect(find.byType(EdrakStatusChip), findsNothing);
      await app.tap(find.bySemanticsLabel(Texts.answer));
      expect(find.text(Texts.noticeChecked), findsOneWidget);
      expect(app.data.call!.state, CallState.answered);
      await app.tap(find.text(Texts.accept));
      await app.until(() => app.data.call!.state == CallState.connected);
      await app.wait();
      expect(find.text(Texts.noticeChecked), findsNothing);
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
    await app.until(() => app.data.call != null);
    await app.wait();
    expect(find.text(Texts.noticeNotChecked), findsOneWidget);
    await app.tap(find.bySemanticsLabel(Texts.answer));
    // There is nothing to agree to.
    expect(find.text(Texts.accept), findsNothing);
    expect(find.text(Texts.noticeChecked), findsNothing);
    await app.tap(find.text(Texts.continueOn));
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
    store.startCall(idOf(Script.normalChat));
    store.acceptNotice().ignore();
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
    await app.acceptNotice();
    expect(find.text(Texts.noConnection), findsOneWidget);
    await app.wait(const Duration(seconds: 2));
    expect(find.byType(CallScreen), findsNothing);
    await app.toTheEnd();
    await app.close();
  });

  testWidgets('a call that ended during a break also ends on the server', (
    tester,
  ) async {
    final app = await openChat(tester, Script.normalChat);
    await app.toTheEnd();
    await app.tap(find.bySemanticsLabel(Texts.call));
    await app.acceptNotice();
    app.backend.breakFor(const Duration(seconds: 8));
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

  /// The call of a script rings on the page.
  Future<OpenApp> rings(WidgetTester tester) async {
    final app = await OpenApp.start(tester, script: Script.bankScamCall);
    await app.until(() => app.data.call != null);
    await app.wait();
    return app;
  }

  for (final (title, press, why)
      in <(String, List<Finder> Function(), EndReason)>[
        (
          'declined while it rings',
          () => [find.bySemanticsLabel(Texts.decline)],
          EndReason.declined,
        ),
        (
          'the notice declined',
          () => [find.bySemanticsLabel(Texts.answer), find.text(Texts.decline)],
          EndReason.noticeDeclined,
        ),
      ]) {
    testWidgets(title, (tester) async {
      final app = await rings(tester);
      for (final button in press()) {
        await app.tap(button);
      }
      expect(find.text(Texts.callEnded), findsOneWidget);
      await app.callIsOver();
      expect(find.byType(CallScreen), findsNothing);
      expect(app.data.calls.single.endReason, why);
      await app.toTheEnd();
      await app.close();
    });
  }

  testWidgets('nobody answers: the page goes away by itself', (tester) async {
    final app = await rings(tester);
    await app.until(() => app.data.call!.over, seconds: 60);
    await app.callIsOver();
    expect(find.byType(CallScreen), findsNothing);
    expect(app.data.calls.single.endReason, EndReason.missed);
    await app.toTheEnd();
    await app.close();
  });

  testWidgets('away from the notice, the bar leads back to it', (tester) async {
    final app = await rings(tester);
    await app.tap(find.bySemanticsLabel(Texts.answer));
    await app.tap(find.bySemanticsLabel(Texts.backToChat));
    expect(find.byType(ChatScreen), findsOneWidget);
    await app.tap(find.byType(CallBar));
    expect(find.text(Texts.accept), findsOneWidget);
    expect(app.data.call!.state, CallState.answered);
    await app.tap(find.text(Texts.decline));
    await app.callIsOver();
    await app.close();
  });

  testWidgets(
    'a break in a call: Reconnecting, then the notice for 5 seconds',
    (tester) async {
      final app = await openChat(tester, Script.normalChat);
      await app.toTheEnd();
      await app.tap(find.bySemanticsLabel(Texts.call));
      await app.acceptNotice();
      await app.until(() => app.data.call!.state == CallState.connected);
      await app.wait();
      expect(find.text(Texts.protected), findsOneWidget);
      app.backend.breakFor(const Duration(seconds: 8));
      await app.wait(const Duration(milliseconds: 300));
      expect(find.text(Texts.reconnecting), findsOneWidget);
      // Nobody can say now that a part checks.
      expect(find.text(Texts.protected), findsNothing);
      expect(find.text(Texts.notChecked), findsOneWidget);
      await app.until(() => app.data.online);
      await app.wait();
      expect(find.text(Texts.reconnecting), findsNothing);
      expect(find.text(Texts.noticeChecked), findsOneWidget);
      expect(find.text(Texts.accept), findsNothing);
      await app.wait(const Duration(seconds: 5));
      expect(find.text(Texts.noticeChecked), findsNothing);
      await app.tap(find.bySemanticsLabel(Texts.endCall));
      await app.callIsOver();
      await app.toTheEnd();
      await app.close();
    },
  );

  testWidgets('somebody calls while I read the notice: their call shows', (
    tester,
  ) async {
    final app = await OpenApp.start(tester, script: Script.bankScamCall);
    app.container
        .read(storeProvider.notifier)
        .startCall(idOf(Script.bankScamCall));
    await tester.pump();
    expect(app.data.call!.notStarted, isTrue);
    await app.until(() => app.data.call!.incoming);
    await app.wait();
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.bySemanticsLabel(Texts.answer), findsOneWidget);
    await app.close();
  });

  testWidgets('only the page of the call lies over the lock of the phone', (
    tester,
  ) async {
    final phone = TestCallPhone();
    final app = await OpenApp.start(
      tester,
      script: Script.bankScamCall,
      calls: phone,
    );
    await app.until(() => app.data.call != null);
    // The chats can still be seen under the page that comes in.
    expect(phone.did.where((one) => one == 'show'), isEmpty);
    await app.wait();
    expect(phone.did.last, 'show');
    await app.tap(find.bySemanticsLabel(Texts.answer));
    await app.tap(find.text(Texts.accept));
    await app.until(() => app.data.call!.state == CallState.connected);
    expect(phone.did, isNot(contains('leave true')));
    // Into the app in the middle of the call: the phone asks for its PIN.
    await app.tap(find.bySemanticsLabel(Texts.backToChat));
    expect(phone.did.last, 'leave true');
    await app.tap(find.byType(CallBar));
    await app.wait();
    expect(phone.did.last, 'show');
    await app.tap(find.bySemanticsLabel(Texts.endCall));
    await app.until(() => app.data.call == null);
    await tester.pump();
    expect(phone.did.last, 'leave false');
    await app.toTheEnd();
    await app.close();
  });

  testWidgets('"Back" puts the app away in a call, and closes it otherwise', (
    tester,
  ) async {
    final phone = TestCallPhone();
    final app = await OpenApp.start(
      tester,
      script: Script.bankScamCall,
      calls: phone,
    );
    PopScope back() => tester.widget<PopScope>(
      find
          .descendant(
            of: find.byType(ShellScreen),
            matching: find.byWidgetPredicate((one) => one is PopScope),
          )
          .first,
    );
    expect(back().canPop, isTrue);
    await app.until(() => app.data.call != null);
    await app.wait();
    final shell = find.byType(ShellScreen, skipOffstage: false);
    expect(shell, findsOneWidget);
    await app.tap(find.bySemanticsLabel(Texts.answer));
    await app.tap(find.text(Texts.accept));
    await app.tap(find.bySemanticsLabel(Texts.backToChat));
    await app.tap(find.bySemanticsLabel(Texts.back));
    expect(find.byType(ChatsPage), findsOneWidget);
    expect(back().canPop, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(phone.did.last, 'hide');
    await app.toTheEnd();
    await app.callIsOver();
    expect(back().canPop, isTrue);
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
      bool reconnecting = false,
      bool noticeOk = true,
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
        noticeOk: noticeOk,
        reconnecting: reconnecting,
      ),
    );
    expect(line(CallState.ringing, id: null, noticeOk: false), isNull);
    expect(line(CallState.answered, incoming: true, noticeOk: false), isNull);
    expect(line(CallState.connected, reconnecting: true), Texts.reconnecting);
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
