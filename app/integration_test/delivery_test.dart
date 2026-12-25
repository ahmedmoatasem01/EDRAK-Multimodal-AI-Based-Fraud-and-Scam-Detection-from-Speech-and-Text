import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/local/store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:uuid/uuid.dart';

import 'mailbox.dart';

/// Task 5.4: the app is killed again and again while messages come in, and loses nothing. `tools/delivery_test.py` kills
/// it, writes the messages, and reads what this says. At its first start it makes an account.
const _invite = String.fromEnvironment('EDRAK_TEST_INVITES');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Without the pages: this is about what is kept.
  testWidgets('takes in what comes', (tester) async {
    final container = ProviderContainer();
    await container.read(phoneFilesProvider).prepare();
    final phone = container.read(onPhoneProvider);
    final backend = container.read(backendProvider);
    if (await phone.read('test_email') == null) {
      final email = 'nour.${const Uuid().v4().substring(0, 8)}@mail.example';
      await backend.startEmail(email);
      await backend.verifyEmail(
        email: email,
        code: await codeFor(email),
        invite: _invite,
      );
      await backend.consent('1');
      await backend.changeName('Nour');
      await phone.write('test_email', email);
    }
    // For the program outside. The address is made up.
    // ignore: avoid_print
    print('DELIVERY account ${await phone.read('test_email')}');
    container.listen(storeProvider, (_, _) {});
    var said = '';
    // It is killed from outside, or stops here.
    for (var i = 0; i < 1200; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final chats = container.read(storeProvider).chats.values;
      final lines = [for (final chat in chats) ...chat.lines];
      final texts = [for (final line in lines) line.text];
      final numbers = [
        for (final (i, line) in lines.indexed)
          line.seq == i + 1 && line.text == 'number ${i + 1}',
      ];
      final now =
          'DELIVERY has ${texts.length} different ${texts.toSet().length} '
          'in order ${!numbers.contains(false)}';
      // ignore: avoid_print
      if (now != said) print(said = now);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
