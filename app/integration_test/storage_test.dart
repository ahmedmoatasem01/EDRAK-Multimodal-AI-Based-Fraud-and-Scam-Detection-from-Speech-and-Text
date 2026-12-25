import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Task 5.2: the chats of a phone, with its real Keychain or Keystore. `tools/storage_test.py` starts it several times,
/// kills it, and copies the file.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('keeps the chats', (tester) async {
    final container = ProviderContainer();
    final files = container.read(phoneFilesProvider);
    await files.prepare();
    final database = await files.open('nour');
    final (kept, _) = await database.load();
    final before = kept.chats['c']?.lines ?? const [];
    final more = ChatLine(
      id: '${before.length}',
      mine: false,
      at: DateTime.now().toUtc(),
      seq: before.length + 1,
      text: 'readable-words-551802',
    );
    final changes = database.between(
      kept,
      kept.copyWith(
        chats: {
          'c': Chat('c', accountId: 'mona', lines: [...before, more]),
        },
      ),
    );
    await database.batch((batch) {
      for (final change in changes) {
        change(batch);
      }
    });
    // For the program outside. The words are made up.
    // ignore: avoid_print
    print(
      'STORAGE found ${before.length} ${before.map((one) => one.text).toSet()}, now one more',
    );
    // It is not closed on purpose: a killed app closes nothing either.
  });
}
