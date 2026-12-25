import 'dart:io';

import 'package:edrak/app.dart';
import 'package:edrak/data/local/encrypted_database.dart';
import 'package:edrak/design/logo.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

/// Runs on a phone, an emulator or the iPhone simulator (task 0.5):
/// `flutter test integration_test/start_test.dart -d <device>`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the app starts with the Welcome page', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: EdrakApp()));
    await tester.pumpAndSettle();
    expect(find.byType(EdrakLogoIntro), findsOneWidget);
    expect(find.byType(ErrorWidget), findsNothing);
  });

  testWidgets('an encrypted database opens on this device', (tester) async {
    final folder = await getApplicationSupportDirectory();
    final file = File('${folder.path}/encryption_test.db');
    if (file.existsSync()) file.deleteSync();
    final database = openEncryptedDatabase(file.path, key: 'ab' * 32);
    final cipher = cipherOf(database);
    // Printed on purpose: the result of the check, not a secret.
    // ignore: avoid_print
    print('PRAGMA cipher = $cipher');
    expect(cipher, isNotEmpty);
    database
      ..execute('CREATE TABLE notes (body TEXT)')
      ..close();
    final start = String.fromCharCodes(file.readAsBytesSync().take(15));
    expect(start, isNot('SQLite format 3'));
    file.deleteSync();
  });
}
