import 'package:sqlite3/sqlite3.dart';

/// The SQLite library in this build cannot encrypt.
///
/// Dart can fall back to a plain SQLite without an error, and the chats would
/// then be readable in the file. So this stops the app instead.
class EncryptionMissing implements Exception {
  @override
  String toString() => 'EncryptionMissing: PRAGMA cipher is empty';
}

/// Opens (or creates) an encrypted database. See [unlock].
Database openEncryptedDatabase(String path, {required String key}) {
  final database = sqlite3.open(path);
  try {
    unlock(database, key);
    return database;
  } catch (_) {
    database.close();
    rethrow;
  }
}

/// The first thing after opening. [key] is 32 random bytes in hex.
///
/// Throws [EncryptionMissing] when the encrypted library is not in the build,
/// and a [SqliteException] when the key is wrong.
void unlock(Database database, String key) {
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) {
    // The key itself must never reach a log.
    throw ArgumentError('The database key must be 64 lowercase hex digits');
  }
  if (cipherOf(database).isEmpty) throw EncryptionMissing();
  database
    ..execute("PRAGMA key = '$key'")
    // Reading is what checks the key.
    ..select('SELECT count(*) FROM sqlite_master')
    // Only the database itself is encrypted, so nothing else may reach the storage.
    ..execute('PRAGMA temp_store = MEMORY')
    ..execute('PRAGMA journal_mode = WAL')
    // What was saved stays, also when the battery dies the moment after: then the server deletes its copy.
    ..execute('PRAGMA synchronous = FULL');
}

/// The name of the cipher, or an empty text when the library cannot encrypt.
String cipherOf(Database database) {
  final rows = database.select('PRAGMA cipher');
  return rows.isEmpty ? '' : '${rows.first.values.first ?? ''}';
}
