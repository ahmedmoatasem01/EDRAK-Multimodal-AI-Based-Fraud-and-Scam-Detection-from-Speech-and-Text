import 'package:edrak/app.dart';
import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:uuid/uuid.dart';

import 'mailbox.dart';

/// Task 7.4: `tools/ring_test.py` starts this app, closes it, locks the phone, and lets it ring. The app only says what it
/// sees, and says yes to the notice.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized()
          .shouldPropagateDevicePointerEvents =
      true;

  testWidgets('says what it sees', (tester) async {
    expect(Config.fakeBackend, isFalse, reason: 'config/server.json');
    final app = ProviderContainer();
    await app.read(phoneFilesProvider).prepare();
    final phone = app.read(onPhoneProvider);
    if (await phone.read('test_email') == null) {
      final backend = app.read(backendProvider);
      final email = 'nour.${const Uuid().v4().substring(0, 8)}@mail.example';
      await phone.write('joined', '1');
      await backend.startEmail(email);
      await backend.verifyEmail(
        email: email,
        code: await codeFor(email),
        invite: given.first,
      );
      await backend.consent('1');
      await backend.changeName('Nour');
      await phone.write('test_email', email);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: EdrakApp(start: await firstPage(phone)),
      ),
    );
    // ignore: avoid_print
    print('RING account ${await phone.read('test_email')}');

    var said = '';
    var chats = 0;
    final end = DateTime.now().add(const Duration(minutes: 12));
    // It is closed from outside, or stops here. With the screen off nothing is drawn, so nothing is waited for here.
    while (DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (tester.binding.lifecycleState != AppLifecycleState.paused) {
        await tester.pump();
      }
      final data = app.read(storeProvider);
      if (data.chats.length != chats) {
        chats = data.chats.length;
        // ignore: avoid_print
        print('RING chats $chats');
      }
      final call = data.call;
      final page = find.byType(CallScreen).evaluate().isNotEmpty;
      final chat = find.byType(ChatScreen).evaluate().isNotEmpty;
      final now = call == null
          ? 'RING no call, page: $page'
          : 'RING ${call.state.name}, page: $page, '
                'notice: ${call.noticeOpen}, warned: ${call.warning != null}, '
                'chat: $chat';
      if (now != said) {
        said = now;
        // ignore: avoid_print
        print(now);
        final speaker = find.bySemanticsLabel(Texts.speaker);
        if (call?.state == CallState.connected && page) {
          final at =
              tester.getCenter(speaker.first) * tester.view.devicePixelRatio;
          // ignore: avoid_print
          print('RING speaker at ${at.dx.round()} ${at.dy.round()}');
          final back =
              tester.getCenter(find.bySemanticsLabel(Texts.backToChat).first) *
              tester.view.devicePixelRatio;
          // ignore: avoid_print
          print('RING back at ${back.dx.round()} ${back.dy.round()}');
        }
      }
      if (call != null && call.incoming && call.noticeOpen && page) {
        final yes = find.text(Texts.continueOn);
        if (yes.evaluate().isNotEmpty) {
          await tester.pump(const Duration(milliseconds: 800));
          await tester.tap(yes, warnIfMissed: false);
        }
      }
      if (call?.state == CallState.connected) await tester.pump();
    }
  }, timeout: const Timeout(Duration(minutes: 15)));
}
