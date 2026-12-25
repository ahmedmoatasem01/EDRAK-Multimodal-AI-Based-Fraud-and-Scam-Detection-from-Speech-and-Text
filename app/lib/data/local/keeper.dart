import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_database.dart';
import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/repositories/server_backend.dart';

/// Null with the fake back end: its people and chats are made up again at every start.
final keeperProvider = Provider<Keeper?>((ref) {
  if (Config.fakeBackend) return null;
  // The store starts empty with every new back end. The keeper before must not write that down as a change.
  ref.watch(backendProvider);
  final phone = ref.watch(onPhoneProvider);
  final files = ref.watch(phoneFilesProvider);
  final keeper = Keeper(
    () async => files.open(await phone.need(ServerBackend.accountKey) ?? ''),
    now: ref.watch(clockProvider),
  );
  ref.onDispose(() => files.leave(keeper.close()));
  return keeper;
});

/// Writes what changes in the store into the database, in the order in which it happened.
class Keeper {
  Keeper(
    this._open, {
    required this._now,
    this._wait = const Duration(seconds: 5),
  });

  /// After a problem, for example a full phone, it is tried again after this long.
  final Duration _wait;

  final Future<PhoneDatabase> Function() _open;
  final DateTime Function() _now;
  PhoneDatabase? _database;
  final _changes = <Change>[];
  Future<(StoreData, Set<String>)?>? _loading;
  Future<void>? _writing;
  Future<void>? _closing;
  Completer<void>? _waiting;
  bool _ready = false;
  bool _closed = false;

  /// What was kept, and the ids of the items that came before. Null when it was closed in the meantime.
  Future<(StoreData, Set<String>)?> load() => _loading ??= _load();

  Future<(StoreData, Set<String>)?> _load() async {
    while (!_closed) {
      try {
        final database = await _open();
        if (_closed) break;
        await database.forgetOldItems(_now());
        final kept = await database.load();
        sounds = await database.sounds();
        if (_closed) break;
        _database = database;
        return kept;
      } on Object {
        // The text of the error can hold what is in the database, so it goes no further.
        await _pause();
      }
    }
    return null;
  }

  /// The voice notes whose sound was kept, and whether the server knows it. After [load].
  Map<String, bool> sounds = const {};

  /// Null when it is not in the file.
  Future<Uint8List?> sound(String noteId) async {
    try {
      final now = await _database?.sound(noteId);
      if (now != null) return now;
      // Its new name can still be on the way into the file.
      await saved();
      return await _database?.sound(noteId);
    } on Object {
      return null;
    }
  }

  /// False before [ready]: then nothing is written.
  bool addSound(String noteId, Uint8List sound, {required bool told}) =>
      _addTo((database) => database.addSound(noteId, sound, told: told));

  void changeSound(String noteId, {String? name, bool? told}) => _addTo(
    (database) => database.changeSound(noteId, name: name, told: told),
  );

  /// The store has what was kept. Before this nothing is written: the file says it already.
  void ready() => _ready = true;

  void changed(StoreData before, StoreData after) {
    if (_database case final database? when _ready && !_closed) {
      _add(database.between(before, after));
    }
  }

  /// [itemId] is dealt with, and what followed from it stands in [changed].
  void item(String itemId) =>
      _addTo((database) => database.item(itemId, _now()));

  bool _addTo(Change Function(PhoneDatabase database) change) {
    if (_database case final database? when _ready && !_closed) {
      _add([change(database)]);
      return true;
    }
    return false;
  }

  /// Ends when everything up to now is in the file. When it does not work, it never ends.
  Future<void> saved() => _writing ?? Future.value();

  void _add(List<Change> changes) {
    if (changes.isEmpty) return;
    _changes.addAll(changes);
    _writing ??= _write();
  }

  Future<void> _write() async {
    // Everything that happens in this moment goes in together, also the item and what followed from it.
    await Future<void>.delayed(Duration.zero);
    while (_changes.isNotEmpty) {
      final now = [..._changes];
      try {
        await _database!.batch((batch) {
          for (final change in now) {
            change(batch);
          }
        });
        _changes.removeRange(0, now.length);
      } on Object {
        // Nobody waits any more, and the server sends again what it got no answer for.
        if (_closed) return;
        await _pause();
      }
    }
    _writing = null;
  }

  Future<void> _pause() async {
    if (_closed) return;
    final waiting = _waiting = Completer();
    final timer = Timer(_wait, () {
      if (!waiting.isCompleted) waiting.complete();
    });
    await waiting.future;
    timer.cancel();
  }

  /// What is on its way is still written.
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _closed = true;
    if (_waiting case final waiting? when !waiting.isCompleted) {
      waiting.complete();
    }
    await _loading;
    await _writing;
  }
}
