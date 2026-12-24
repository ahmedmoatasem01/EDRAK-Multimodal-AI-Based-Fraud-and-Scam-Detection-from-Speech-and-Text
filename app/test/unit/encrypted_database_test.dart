import 'dart:io';

import 'package:edrak/data/local/encrypted_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  final key = 'ab' * 32;
  late Directory folder;
  late String path;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('edrak_db_test');
    path = '${folder.path}/test.db';
  });
  tearDown(() => folder.deleteSync(recursive: true));

  test('the file is encrypted and opens again only with its key', () {
    final database = openEncryptedDatabase(path, key: key);
    expect(cipherOf(database), isNotEmpty);
    database
      ..execute('CREATE TABLE notes (body TEXT)')
      ..execute("INSERT INTO notes VALUES ('readable words')")
      ..close();

    final bytes = String.fromCharCodes(File(path).readAsBytesSync());
    expect(bytes, isNot(contains('readable words')));
    expect(bytes, isNot(startsWith('SQLite format 3')));

    final again = openEncryptedDatabase(path, key: key);
    expect(
      again.select('SELECT body FROM notes').single['body'],
      'readable words',
    );
    again.close();

    expect(
      () => openEncryptedDatabase(path, key: 'cd' * 32),
      throwsA(isA<SqliteException>()),
    );
  });

  test('a badly formed key is refused, and not repeated in the error', () {
    expect(
      () => openEncryptedDatabase(path, key: "x'; --"),
      throwsA(
        isA<ArgumentError>().having((e) => '$e', 'text', isNot(contains('--'))),
      ),
    );
  });
}
