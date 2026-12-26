import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:drift/isolate.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:edrak/data/local/encrypted_database.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_database.dart';

final phoneFilesProvider = Provider<PhoneFiles>(
  (ref) => PhoneFiles(
    ref.watch(onPhoneProvider),
    getApplicationSupportDirectory,
    keepOut: Platform.isIOS ? _keepOutOfBackups : (_) async {},
  ),
);

/// Android leaves the whole app out of its backups (`AndroidManifest.xml`). On an iPhone it is said for each folder,
/// in `AppDelegate.swift`.
Future<void> _keepOutOfBackups(String path) =>
    const MethodChannel('edrak/files').invokeMethod('keepOutOfBackups', path);

/// The folder with the chats of this phone, and the key to it.
///
/// The key lies in the Keychain or behind the Keystore and never leaves the phone. So a copy of the folder is of no use.
class PhoneFiles {
  PhoneFiles(this._phone, this._place, {required this._keepOut});

  static const _keyName = 'database_key';

  final OnPhone _phone;
  final Future<Directory> Function() _place;
  final Future<void> Function(String path) _keepOut;
  PhoneDatabase? _open;

  /// The database that is open now. For tests.
  @visibleForTesting
  PhoneDatabase? get nowOpen => _open;
  Future<void> _leaving = Future.value();

  Future<Directory> get _folder async =>
      Directory('${(await _place()).path}/private');

  Future<File> get _file async => File('${(await _folder).path}/chats.db');

  /// Before anything is read from the phone. An iPhone keeps the keys of an app that was taken off, and the next owner
  /// of the phone would be signed in with them. The folder goes with the app, so without it this is a new install.
  Future<void> prepare() async {
    final folder = await _folder;
    if (!folder.existsSync()) {
      await _phone.clear();
      await folder.create(recursive: true);
    }
    try {
      await _keepOut(folder.path);
    } on Exception {
      // In a backup the chats cannot be read either, because the key is not in it.
    }
  }

  /// The database of [accountId]. What belongs to somebody else is erased first.
  ///
  /// Throws when the key cannot be read now, for example before the first unlock of an iPhone after it was switched on.
  /// Then nothing is lost, and it works later.
  Future<PhoneDatabase> open(String accountId) async {
    await close();
    final file = await _file;
    await file.parent.create(recursive: true);
    var key = await _phone.need(_keyName);
    if (key == null) {
      // Without its key a file is worth nothing.
      await _delete(file);
      key = _newKey();
      await _phone.keep(_keyName, key);
    }
    var database = _database(file, key);
    try {
      final owner = await database.owner;
      if (owner != accountId) {
        if (owner != null) {
          await database.close();
          await _delete(file);
          database = _database(file, key);
        }
        await database.setOwner(accountId);
      }
      return _open = database;
    } catch (error) {
      await database.close();
      if (!_isUnreadable(error)) rethrow;
      // Damaged, or written with another key. The chats in it are lost, and the app goes on with an empty file.
      await _delete(file);
      final empty = _database(file, key);
      await empty.setOwner(accountId);
      return _open = empty;
    }
  }

  /// The next person who signs in finds nothing.
  Future<void> erase() async {
    await close();
    await _delete(await _file);
    await _phone.write(_keyName, null);
  }

  /// Somebody still writes until [end]. Nothing is closed or erased before. It can be more than one at a time.
  void leave(Future<void> end) => _leaving = Future.wait([_leaving, end]);

  Future<void> close() async {
    await _leaving;
    await _open?.close();
    _open = null;
  }

  static PhoneDatabase _database(File file, String key) => PhoneDatabase(
    NativeDatabase.createInBackground(
      file,
      setup: (database) => unlock(database, key),
    ),
  );

  static bool _isUnreadable(Object error) {
    final cause = error is DriftRemoteException ? error.remoteCause : error;
    // SQLITE_CORRUPT and SQLITE_NOTADB.
    return cause is SqliteException &&
        const {11, 26}.contains(cause.resultCode);
  }

  static Future<void> _delete(File file) async {
    // The other two hold what was written last.
    for (final part in ['', '-wal', '-shm', '-journal']) {
      final one = File('${file.path}$part');
      if (one.existsSync()) await one.delete();
    }
  }

  static String _newKey() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 32; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}
