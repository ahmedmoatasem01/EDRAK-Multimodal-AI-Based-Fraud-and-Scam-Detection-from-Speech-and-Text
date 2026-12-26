import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/encrypted_database.dart';
import 'package:edrak/data/local/keeper.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_database.dart';
import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/features/profile/leave_account.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../hand_backend.dart';
import '../long_chat.dart';
import '../still_store.dart';

/// Everything that is kept, as text, so that two of them can be compared.
String written(StoreData data) => const JsonEncoder.withIndent(' ').convert({
  'loaded': data.loaded,
  'me': data.me,
  'people': data.people,
  'gone': [...data.gone],
  'calls': data.calls,
  'alerts': [
    for (final one in data.alerts) [one.seen, one.decision],
  ],
  'chats': {
    for (final chat in data.chats.values)
      chat.id: [
        chat.accountId,
        chat.current,
        chat.hidden,
        chat.deliveredUpTo,
        chat.readUpTo,
        chat.seenUpTo,
        chat.facts,
        for (final line in chat.lines)
          [
            line.id,
            line.mine,
            line.at.microsecondsSinceEpoch,
            line.eventId,
            line.seq,
            line.text,
            line.note,
            line.state.name,
          ],
      ],
  },
});

/// Task 5.2, with real files.
void main() {
  late Directory place;
  late MemoryPhone phone;
  final opened = <PhoneFiles>[];

  setUp(() {
    // One after the other, not at the same time.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    place = Directory.systemTemp.createTempSync('edrak_files_test');
    phone = MemoryPhone();
  });
  tearDown(() async {
    for (final files in opened) {
      await files.close();
    }
    opened.clear();
    place.deleteSync(recursive: true);
  });

  /// As a new start of the app. The one before is closed: it had the only way to the file.
  Future<PhoneFiles> files({List<String>? keptOut}) async {
    for (final one in opened) {
      await one.close();
    }
    final one = PhoneFiles(
      phone,
      () async => place,
      keepOut: (path) async => keptOut?.add(path),
    );
    opened.add(one);
    return one;
  }

  File file() => File('${place.path}/private/chats.db');

  /// Everything that lies in the folder of the app.
  String everything() => [
    for (final one in place.listSync(recursive: true).whereType<File>())
      latin1.decode(one.readAsBytesSync()),
  ].join();

  Future<void> write(PhoneDatabase database, StoreData data) async {
    final changes = database.between(const StoreData(), data);
    await database.batch((batch) {
      for (final change in changes) {
        change(batch);
      }
    });
  }

  StoreData oneChat(String text) => StoreData(
    chats: {
      'c': Chat(
        'c',
        accountId: 'mona',
        lines: [
          ChatLine(
            id: 'e1',
            mine: false,
            at: DateTime.utc(2026),
            eventId: 'e1',
            seq: 1,
            text: text,
          ),
        ],
      ),
    },
  );

  test('a copied file cannot be read', () async {
    const words = 'send me the code 551802';
    final one = await files();
    await one.prepare();
    final database = await one.open('nour');
    await write(database, oneChat(words));
    // While it is open the newest words lie in a second file.
    expect(
      place.listSync(recursive: true).whereType<File>().length,
      greaterThan(1),
    );
    final whileOpen = everything();
    final copy = '${place.path}/copy.db';
    await database.close();
    file().copySync(copy);
    for (final bytes in [whileOpen, everything()]) {
      expect(bytes.length, greaterThan(4000));
      for (final word in [
        words,
        '551802',
        'mona',
        'CREATE TABLE',
        'SQLite format',
      ]) {
        expect(bytes, isNot(contains(word)));
      }
    }
    // With the right key the words are there, so the search above means something.
    final key = phone.values['database_key']!;
    final right = openEncryptedDatabase(copy, key: key);
    expect(right.select('SELECT words FROM lines').single['words'], words);
    right.close();
    expect(
      () => openEncryptedDatabase(copy, key: 'ab' * 32),
      throwsA(isA<SqliteException>()),
    );
  });

  test('every phone makes a key of its own', () async {
    final keys = <String>{};
    for (var i = 0; i < 3; i++) {
      phone.values.clear();
      await (await files()).open('nour');
      keys.add(phone.values['database_key']!);
      await opened.last.erase();
    }
    expect(keys.length, 3);
    expect(keys, everyElement(matches(RegExp(r'^[0-9a-f]{64}$'))));
  });

  test('what was kept comes back as it was', () async {
    final data = longChat(200);
    var one = await files();
    await write(await one.open('nour'), data);
    one = await files();
    final (kept, _) = await (await one.open('nour')).load();
    expect(written(kept), written(data));
    expect(kept.chats['chat-bank']!.lines.length, 200);
  });

  test('a storage that cannot be opened now loses nothing', () async {
    await write(await (await files()).open('nour'), oneChat('hello'));
    phone.locked = true;
    await expectLater(
      (await files()).open('nour'),
      throwsA(isA<PlatformException>()),
    );
    phone.locked = false;
    final (kept, _) = await (await (await files()).open('nour')).load();
    expect(kept.chats['c']!.lines.single.text, 'hello');
  });

  test('without its key, or damaged, it starts empty', () async {
    await write(await (await files()).open('nour'), oneChat('hello'));
    await opened.last.erase();
    await write(await (await files()).open('nour'), oneChat('hello'));
    phone.values['database_key'] = 'ab' * 32;
    var (kept, _) = await (await (await files()).open('nour')).load();
    expect(kept.chats, isEmpty);

    await opened.last.erase();
    file().parent.createSync();
    file().writeAsBytesSync(List.filled(8192, 7));
    (kept, _) = await (await (await files()).open('nour')).load();
    expect(kept.chats, isEmpty);
    // It works from then on.
    await write(await (await files()).open('nour'), oneChat('again'));
    (kept, _) = await (await (await files()).open('nour')).load();
    expect(kept.chats['c']!.lines.single.text, 'again');
  });

  test('somebody else finds nothing', () async {
    await write(await (await files()).open('nour'), oneChat('hello'));
    final (kept, _) = await (await (await files()).open('mona')).load();
    expect(kept.chats, isEmpty);
    final (back, _) = await (await (await files()).open('nour')).load();
    expect(back.chats, isEmpty);
  });

  test('erasing takes the file and the key away', () async {
    final one = await files();
    await write(await one.open('nour'), oneChat('hello'));
    await one.erase();
    expect(place.listSync(recursive: true).whereType<File>(), isEmpty);
    expect(phone.values, isEmpty);
  });

  test('a new install forgets the keys of the one before', () async {
    phone.values['refresh_token'] = 'of the owner before';
    phone.locked = true;
    // As long as they cannot be taken away, it stays a new install.
    await expectLater(
      (await files()).prepare(),
      throwsA(isA<PlatformException>()),
    );
    phone.locked = false;
    final out = <String>[];
    await (await files(keptOut: out)).prepare();
    expect(phone.values, isEmpty);
    expect(out.single, endsWith('/private'));
    phone.values['refresh_token'] = 'mine';
    await (await files(keptOut: out)).prepare();
    expect(phone.values, isNotEmpty);
    expect(out.length, 2);
  });

  // --- The store on top of it ---

  late HandBackend backend;
  late PhoneFiles app;
  late PhoneDatabase database;

  /// The app starts. Before that the one that ran is gone, with everything it had only in its memory.
  Future<ProviderContainer> start() async {
    backend = HandBackend();
    app = await files();
    final container = ProviderContainer(
      overrides: [
        backendProvider.overrideWithValue(backend),
        onPhoneProvider.overrideWithValue(phone),
        phoneFilesProvider.overrideWithValue(app),
        keeperProvider.overrideWith((ref) {
          final keeper = Keeper(
            () async => database = await app.open('nour'),
            now: DateTime.now,
            wait: const Duration(milliseconds: 50),
          );
          ref.onDispose(() => app.leave(keeper.close()));
          return keeper;
        }),
      ],
    );
    container.listen(storeProvider, (_, _) {});
    // Ten seconds: a computer that runs all checks at once is slow.
    for (var i = 0; i < 1000 && backend.starts == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(backend.starts, 1);
    return container;
  }

  Future<void> until(bool Function() what) async {
    for (var i = 0; i < 200 && !what(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(what(), isTrue);
  }

  List<String> acks() => [
    for (final one in backend.sent.whereType<Ack>()) ...one.itemIds,
  ];

  test('after a new start everything is there', () async {
    var container = await start();
    final store = container.read(storeProvider.notifier);
    backend
      ..say(message(1))
      ..say(message(2, note: const VoiceNote(noteId: 'n', durationS: 14.5)))
      ..say(decision(1, Level.safe))
      ..say(decision(2, Level.helpNow, event: 'e2'))
      ..say(const ContactGoneItem(itemId: 'g', accountId: 'omar'))
      ..say(
        const ChatStatus(conversationId: 'c', deliveredUpTo: 5, readUpTo: 4),
      );
    store
      ..markSeen('c')
      ..hideWarning('c')
      ..seeAlerts()
      ..send('c', 'my answer');
    await until(() => acks().length == 5);
    final before = container.read(storeProvider);
    expect(before.alerts.single.seen, isTrue);
    container.dispose();

    container = await start();
    final after = container.read(storeProvider);
    expect(written(after), written(before));
    expect(after.chats['c']!.unread, 0);
    expect(after.chats['c']!.level, Level.helpNow);

    // What I had read is said again.
    backend.online
      ..value = false
      ..value = true;
    expect(backend.sent.whereType<Read>().single.upToSeq, 2);

    // The server sends again what it got no answer for. It changes nothing, and gets its answer.
    backend
      ..say(message(1))
      ..say(decision(2, Level.helpNow, event: 'e2'));
    await until(() => acks().length == 2);
    expect(written(container.read(storeProvider)), written(before));
    container.dispose();
  });

  test('an item is acknowledged only after it is in the file', () async {
    final container = await start();
    await database.customStatement('ALTER TABLE items RENAME TO away');
    backend.say(message(1));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(acks(), isEmpty);
    expect(container.read(storeProvider).chats['c']!.lines.length, 1);
    await database.customStatement('ALTER TABLE away RENAME TO items');
    await until(() => acks().isNotEmpty);
    expect(acks(), ['m1']);
    final rows = await database.customSelect('SELECT id FROM lines').get();
    expect(rows.single.data['id'], 'e1');
    container.dispose();
  });

  test(
    'many items are acknowledged together, each after it is saved',
    () async {
      final container = await start();
      Future<int> inFile() async =>
          (await database
                  .customSelect('SELECT count(*) AS n FROM items')
                  .getSingle())
              .read<int>('n');
      backend.onSend = (message) async {
        if (message is! Ack) return;
        // At this moment, and not a little later.
        final asked = acks().length;
        expect(await inFile(), greaterThanOrEqualTo(asked));
      };
      for (var i = 1; i <= 300; i++) {
        backend.say(message(i));
        if (i % 50 == 0) await Future<void>.delayed(Duration.zero);
      }
      await until(() => acks().length == 300);
      expect(acks().toSet().length, 300);
      expect(backend.sent.whereType<Ack>().length, lessThan(20));
      container.dispose();
    },
  );

  test('a message that was not sent goes out after a new start', () async {
    var container = await start();
    backend.say(message(1));
    backend.online.value = false;
    container.read(storeProvider.notifier).send('c', 'still here');
    final id = container.read(storeProvider).chats['c']!.last!.id;
    await Future<void>.delayed(const Duration(milliseconds: 200));
    container.dispose();

    container = await start();
    final last = container.read(storeProvider).chats['c']!.last!;
    expect(
      (last.id, last.text, last.state),
      (id, 'still here', LineState.sending),
    );
    backend.online
      ..value = false
      ..value = true;
    final sent = backend.sent.whereType<SendMessage>().single;
    expect((sent.clientId, sent.text), (id, 'still here'));
    container.dispose();
  });

  test(
    'a message without its decision says "Not checked" after a new start',
    () async {
      var container = await start();
      backend
        ..say(message(1))
        ..say(message(2))
        ..say(decision(1, Level.safe));
      await until(() => acks().length == 3);
      container.dispose();
      container = await start();
      final chat = container.read(storeProvider).chats['c']!;
      expect(chat.checkOf(chat.lines[0]), CheckState.checked);
      expect(chat.checkOf(chat.lines[1]), CheckState.notChecked);
      // It can still come.
      backend.say(decision(2, Level.safe, event: 'e2'));
      final now = container.read(storeProvider).chats['c']!;
      expect(now.checkOf(now.lines[1]), CheckState.checked);
      container.dispose();
    },
  );

  for (final forGood in [true, false]) {
    test(
      'leaving the account ${forGood ? 'erases' : 'keeps'} the chats',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        var container = await start();
        phone.values['account_id'] = 'nour';
        backend.say(message(1));
        final router = GoRouter(
          routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())],
        );
        // At once, while the message is still on its way into the file.
        await forgetAccount(container, router, page: '/', forGood: forGood);
        expect(container.read(storeProvider).chats, isEmpty);
        if (forGood) {
          expect(place.listSync(recursive: true).whereType<File>(), isEmpty);
          expect(phone.values.keys, isNot(contains('database_key')));
          expect(phone.values.keys, isNot(contains('account_id')));
        }
        container.dispose();
        container = await start();
        expect(
          container.read(storeProvider).chats['c']?.lines.length,
          forGood ? null : 1,
        );
        container.dispose();
        router.dispose();
      },
    );
  }

  // --- Voice notes ---

  Uint8List sound(int start) =>
      Uint8List.fromList([for (var i = 0; i < 3000; i++) (start + i) % 251]);

  MessageItem note(int seq) =>
      message(seq, note: VoiceNote(noteId: 'n$seq', durationS: 3));

  void reconnect() => backend.online
    ..value = false
    ..value = true;

  test(
    'a voice note is fetched at once and heard without a connection',
    () async {
      var container = await start();
      backend.sounds['n1'] = sound(1);
      backend.say(note(1));
      await until(() => backend.aboutNotes.contains('received n1'));
      expect(backend.aboutNotes, ['audio n1', 'received n1']);
      // It is in the file, but nobody can read it there.
      await database.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
      expect(
        everything(),
        isNot(contains(latin1.decode(sound(1).sublist(0, 60)))),
      );
      container.dispose();

      container = await start();
      reconnect();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(backend.aboutNotes, isEmpty);
      backend.online.value = false;
      final store = container.read(storeProvider.notifier);
      expect(await store.soundOf('n1'), sound(1));
      container.dispose();
    },
  );

  test('the server hears "received" only after the sound is saved', () async {
    final container = await start();
    await database.customStatement('ALTER TABLE sounds RENAME TO away');
    backend.sounds['n1'] = sound(1);
    backend.say(note(1));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(backend.aboutNotes, ['audio n1']);
    final store = container.read(storeProvider.notifier);
    expect(await store.soundOf('n1'), sound(1));
    await database.customStatement('ALTER TABLE away RENAME TO sounds');
    await until(() => backend.aboutNotes.length == 2);
    expect(backend.aboutNotes.last, 'received n1');
    expect((await database.sounds()).keys, ['n1']);
    container.dispose();
  });

  test('what broke off goes on, also after a new start', () async {
    var container = await start();
    for (var i = 1; i <= 3; i++) {
      backend.sounds['n$i'] = sound(i);
    }
    // The item comes, but not the sound.
    backend
      ..notesBreak = true
      ..say(note(1))
      ..say(note(2));
    await until(() => acks().length == 2);
    expect(await database.sounds(), isEmpty);
    container.dispose();

    container = await start();
    // Only one of them is there. The other was given up.
    backend.sounds['n2'] = sound(2);
    reconnect();
    await until(() => backend.aboutNotes.length == 3);
    expect(backend.aboutNotes, ['audio n1', 'audio n2', 'received n2']);
    reconnect();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(backend.aboutNotes.length, 3);
    // A tap asks again.
    final store = container.read(storeProvider.notifier);
    await expectLater(store.soundOf('n1'), throwsA(isA<BackendException>()));
    container.dispose();
  });

  test('"received" is said again until the server hears it', () async {
    var container = await start();
    backend.sounds['n1'] = sound(1);
    backend.say(note(1));
    await until(() => backend.aboutNotes.length == 2);
    // As if the app was closed before the answer came.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await database.customStatement('UPDATE sounds SET told = 0');
    container.dispose();
    container = await start();
    reconnect();
    await until(() => backend.aboutNotes.isNotEmpty);
    expect(backend.aboutNotes, ['received n1']);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(await database.sounds(), {'n1': true});
    container.dispose();
  });

  test('my voice note goes out after a new start, and stays mine', () async {
    var container = await start();
    backend.say(message(1));
    backend.online.value = false;
    container.read(storeProvider.notifier).sendNote('c', 3, sound(7));
    final id = container.read(storeProvider).chats['c']!.last!.id;
    await Future<void>.delayed(const Duration(milliseconds: 200));
    container.dispose();

    container = await start();
    var last = container.read(storeProvider).chats['c']!.last!;
    expect((last.id, last.state), (id, LineState.sending));
    // Twice, and still it goes out once.
    reconnect();
    reconnect();
    await until(
      () => container.read(storeProvider).chats['c']!.last!.seq != null,
    );
    expect(backend.aboutNotes, ['send $id']);
    expect(backend.sounds['n-$id'], sound(7));
    last = container.read(storeProvider).chats['c']!.last!;
    expect((last.state, last.note!.noteId), (LineState.sent, 'n-$id'));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    container.dispose();

    container = await start();
    reconnect();
    final store = container.read(storeProvider.notifier);
    expect(await store.soundOf('n-$id'), sound(7));
    expect(backend.aboutNotes, isEmpty);
    container.dispose();
  });

  test('a file from before voice notes gets the new table', () async {
    final one = await files();
    await one.prepare();
    var database = await one.open('nour');
    await write(database, oneChat('an old message'));
    await database.customStatement('DROP TABLE sounds');
    await database.customStatement('PRAGMA user_version = 1');
    database = await (await files()).open('nour');
    expect(await database.sounds(), isEmpty);
    final (kept, _) = await database.load();
    expect(kept.chats['c']!.lines.single.text, 'an old message');
  });

  test('a long history opens fast', () async {
    final data = longChat();
    await write(await (await files()).open('nour'), data);
    final watch = Stopwatch()..start();
    final (kept, _) = await (await (await files()).open('nour')).load();
    final opening = watch.elapsedMilliseconds;
    expect(kept.chats['chat-bank']!.lines.length, 5000);
    // One new message in it.
    final chat = kept.chats['chat-bank']!;
    final more = chat.copyWith(
      lines: [
        ...chat.lines,
        ChatLine(id: 'new', mine: true, at: DateTime.utc(2026), text: 'hi'),
      ],
    );
    final after = kept.copyWith(chats: {...kept.chats, chat.id: more});
    watch.reset();
    final changes = database.between(kept, after);
    final looking = watch.elapsedMicroseconds;
    expect(changes.length, 1);
    printOnFailure('opened in $opening ms, looked in $looking µs');
    // ignore: avoid_print
    print(
      '5,000 messages: opened in $opening ms, one more found in $looking µs',
    );
    expect(opening, lessThan(5000));
  });
}
