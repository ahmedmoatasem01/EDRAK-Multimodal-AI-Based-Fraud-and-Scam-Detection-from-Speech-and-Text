import 'dart:convert';

import 'package:drift/drift.dart';

import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';

part 'phone_database.g.dart';

// What came from the server as one piece and is only read as one piece is kept as JSON.

@DataClassName('ChatRow')
class ChatTable extends Table {
  @override
  String get tableName => 'chats';

  TextColumn get id => text()();
  TextColumn get accountId => text().nullable()();
  TextColumn get current => text().nullable()();
  BoolColumn get hidden => boolean()();
  IntColumn get deliveredUpTo => integer()();
  IntColumn get readUpTo => integer()();
  IntColumn get seenUpTo => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('LineRow')
class LineTable extends Table {
  @override
  String get tableName => 'lines';

  TextColumn get id => text()();
  TextColumn get chatId => text()();
  BoolColumn get mine => boolean()();

  /// In microseconds, UTC.
  IntColumn get at => integer()();
  TextColumn get eventId => text().nullable()();
  IntColumn get seq => integer().nullable()();
  TextColumn get words => text().nullable()();
  TextColumn get noteId => text().nullable()();
  RealColumn get seconds => real().nullable()();
  TextColumn get state => textEnum<LineState>()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('FactRow')
class FactTable extends Table {
  @override
  String get tableName => 'facts';

  TextColumn get eventId => text()();
  TextColumn get chatId => text()();
  TextColumn get decision => text()();

  @override
  Set<Column> get primaryKey => {eventId};
}

@DataClassName('PersonRow')
class PersonTable extends Table {
  @override
  String get tableName => 'people';

  TextColumn get accountId => text()();
  TextColumn get contact => text()();

  @override
  Set<Column> get primaryKey => {accountId};
}

@DataClassName('CallRow')
class CallTable extends Table {
  @override
  String get tableName => 'calls';

  TextColumn get callId => text()();
  TextColumn get item => text()();

  @override
  Set<Column> get primaryKey => {callId};
}

@DataClassName('AlertRow')
class AlertTable extends Table {
  @override
  String get tableName => 'alerts';

  /// Grows with every new one.
  IntColumn get place => integer().autoIncrement()();
  TextColumn get id => text().unique()();
  TextColumn get decision => text()();
  BoolColumn get seen => boolean()();
}

/// Items of the server that are saved already. It sends one again when the `ack` got lost.
@DataClassName('ItemRow')
class ItemTable extends Table {
  @override
  String get tableName => 'items';

  TextColumn get id => text()();
  IntColumn get at => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// The sound of voice notes, my own and theirs.
@DataClassName('SoundRow')
class SoundTable extends Table {
  @override
  String get tableName => 'sounds';

  TextColumn get noteId => text()();
  BlobColumn get sound => blob()();

  /// The server knows that it is here, and needs it no more.
  BoolColumn get told => boolean()();

  @override
  Set<Column> get primaryKey => {noteId};
}

/// Single things: whose data this is, my profile, the deleted accounts, and whether the chats were loaded once.
@DataClassName('OneRow')
class OneTable extends Table {
  @override
  String get tableName => 'ones';

  TextColumn get name => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {name};
}

/// One step of saving. Many of them go into the file together.
typedef Change = void Function(Batch batch);

/// The chats of one account, in an encrypted file on this phone and nowhere else.
@DriftDatabase(
  tables: [
    ChatTable,
    LineTable,
    FactTable,
    PersonTable,
    CallTable,
    AlertTable,
    ItemTable,
    SoundTable,
    OneTable,
  ],
)
class PhoneDatabase extends _$PhoneDatabase {
  PhoneDatabase(super.executor);

  /// The server keeps an item for 30 days at most, so nobody asks about an older one.
  static const itemTime = Duration(days: 31);

  static const _owner = 'owner';
  static const _me = 'me';
  static const _gone = 'gone';
  static const _loaded = 'loaded';

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrator, from, to) async {
      if (from < 2) await migrator.createTable(soundTable);
    },
  );

  Future<String?> get owner => _one(_owner);

  Future<void> setOwner(String accountId) =>
      into(oneTable)
          .insertOnConflictUpdate(OneRow(name: _owner, value: accountId));

  Future<String?> _one(String name) =>
      (select(oneTable)..where((one) => one.name.equals(name)))
          .map((one) => one.value)
          .getSingleOrNull();

  Future<void> forgetOldItems(DateTime now) =>
      (delete(itemTable)..where(
            (one) => one.at.isSmallerThanValue(
              now.subtract(itemTime).microsecondsSinceEpoch,
            ),
          ))
          .go();

  /// Everything that was saved, and the ids of the saved items.
  Future<(StoreData, Set<String>)> load() async {
    final lines = <String, List<ChatLine>>{};
    // What is not sent yet comes last, in the order in which it was written.
    final inOrder = select(lineTable)
      ..orderBy([
        (line) => OrderingTerm(expression: line.seq, nulls: NullsOrder.last),
        (line) => OrderingTerm(expression: line.at),
      ]);
    for (final row in await inOrder.get()) {
      (lines[row.chatId] ??= []).add(
        ChatLine(
          id: row.id,
          mine: row.mine,
          at: DateTime.fromMicrosecondsSinceEpoch(row.at, isUtc: true),
          eventId: row.eventId,
          seq: row.seq,
          text: row.words,
          note: row.noteId == null
              ? null
              : VoiceNote(noteId: row.noteId!, durationS: row.seconds!),
          state: row.state,
        ),
      );
    }
    final facts = <String, Map<String, Decision>>{};
    for (final row in await select(factTable).get()) {
      (facts[row.chatId] ??= {})[row.eventId] = _decision(row.decision);
    }
    final chats = {
      for (final row in await select(chatTable).get())
        row.id: Chat(
          row.id,
          accountId: row.accountId,
          lines: lines[row.id] ?? const [],
          facts: facts[row.id] ?? const {},
          current: row.current == null ? null : _decision(row.current!),
          hidden: row.hidden,
          deliveredUpTo: row.deliveredUpTo,
          readUpTo: row.readUpTo,
          seenUpTo: row.seenUpTo,
        ),
    };
    final newestFirst = select(alertTable)
      ..orderBy([(one) => OrderingTerm.desc(one.place)]);
    final me = await _one(_me);
    final gone = await _one(_gone);
    final data = StoreData(
      loaded: await _one(_loaded) != null,
      me: me == null ? null : Profile.fromJson(_map(me)),
      people: {
        for (final row in await select(personTable).get())
          row.accountId: Contact.fromJson(_map(row.contact)),
      },
      gone: {if (gone != null) ...(jsonDecode(gone) as List).cast<String>()},
      chats: chats,
      calls: [
        for (final row in await select(callTable).get())
          ServerItem.fromJson(_map(row.item)) as CallItem,
      ]..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
      alerts: [
        for (final row in await newestFirst.get())
          Alert(_decision(row.decision), seen: row.seen),
      ],
    );
    final known = {for (final row in await select(itemTable).get()) row.id};
    return (data, known);
  }

  /// The voice notes whose sound is here, and whether the server knows it.
  Future<Map<String, bool>> sounds() async {
    final here = selectOnly(soundTable)
      ..addColumns([soundTable.noteId, soundTable.told]);
    return {
      for (final row in await here.get())
        row.read(soundTable.noteId)!: row.read(soundTable.told)!,
    };
  }

  Future<Uint8List?> sound(String noteId) =>
      (select(soundTable)..where((one) => one.noteId.equals(noteId)))
          .map((one) => one.sound)
          .getSingleOrNull();

  Change addSound(String noteId, Uint8List sound, {required bool told}) =>
      (batch) => batch.insert(
        soundTable,
        SoundRow(noteId: noteId, sound: sound, told: told),
        mode: InsertMode.insertOrReplace,
      );

  Change changeSound(String noteId, {String? name, bool? told}) =>
      (batch) => batch.update(
        soundTable,
        SoundTableCompanion(
          noteId: Value.absentIfNull(name),
          told: Value.absentIfNull(told),
        ),
        where: (one) => one.noteId.equals(noteId),
      );

  static Map<String, dynamic> _map(String text) =>
      jsonDecode(text) as Map<String, dynamic>;

  static Decision _decision(String text) => Decision.fromJson(_map(text));

  Change item(String id, DateTime at) =>
      (batch) => batch.insert(
        itemTable,
        ItemRow(id: id, at: at.microsecondsSinceEpoch),
        mode: InsertMode.insertOrIgnore,
      );

  /// What has to be written so that the file says [after]. Both share everything that did not change, so this only
  /// looks whether two things are the same one.
  List<Change> between(StoreData before, StoreData after) {
    final changes = <Change>[];
    void put<T extends Table, R>(TableInfo<T, R> table, Insertable<R> row) =>
        changes.add(
          (batch) => batch.insert(table, row, mode: InsertMode.insertOrReplace),
        );
    void one(String name, Object? value) =>
        put(oneTable, OneRow(name: name, value: jsonEncode(value)));

    if (!identical(before.chats, after.chats)) {
      for (final chat in after.chats.values) {
        final old = before.chats[chat.id];
        if (!identical(old, chat)) _chat(old, chat, put);
      }
    }
    if (!identical(before.people, after.people)) {
      for (final person in after.people.values) {
        if (!identical(before.people[person.accountId], person)) {
          put(
            personTable,
            PersonRow(accountId: person.accountId, contact: jsonEncode(person)),
          );
        }
      }
      for (final id in before.people.keys) {
        if (after.people.containsKey(id)) continue;
        changes.add(
          (batch) =>
              batch.deleteWhere(personTable, (one) => one.accountId.equals(id)),
        );
      }
    }
    if (!identical(before.calls, after.calls)) {
      final old = Set<CallItem>.identity()..addAll(before.calls);
      for (final call in after.calls) {
        if (old.contains(call)) continue;
        put(callTable, CallRow(callId: call.callId, item: jsonEncode(call)));
      }
    }
    if (!identical(before.alerts, after.alerts)) {
      final old = Set<Alert>.identity()..addAll(before.alerts);
      // The oldest first, so that the newest gets the highest place.
      for (final alert in after.alerts.reversed) {
        if (!old.contains(alert)) changes.add(_alert(alert));
      }
    }
    if (!identical(before.me, after.me)) one(_me, after.me);
    if (!identical(before.gone, after.gone)) one(_gone, [...after.gone]);
    if (before.loaded != after.loaded) one(_loaded, after.loaded);
    return changes;
  }

  Change _alert(Alert alert) {
    final decision = alert.decision;
    final row = AlertTableCompanion.insert(
      id: '${decision.cardId} ${decision.revision}',
      decision: jsonEncode(decision),
      seen: alert.seen,
    );
    return (batch) => batch.insert(
      alertTable,
      row,
      // It keeps its place.
      onConflict: DoUpdate(
        (_) => AlertTableCompanion(seen: Value(alert.seen)),
        target: [alertTable.id],
      ),
    );
  }

  void _chat(
    Chat? old,
    Chat chat,
    void Function<T extends Table, R>(TableInfo<T, R>, Insertable<R>) put,
  ) {
    // "typing" and "late" hold only for the moment.
    if (old == null ||
        old.accountId != chat.accountId ||
        !identical(old.current, chat.current) ||
        old.hidden != chat.hidden ||
        old.deliveredUpTo != chat.deliveredUpTo ||
        old.readUpTo != chat.readUpTo ||
        old.seenUpTo != chat.seenUpTo) {
      put(
        chatTable,
        ChatRow(
          id: chat.id,
          accountId: chat.accountId,
          current: chat.current == null ? null : jsonEncode(chat.current),
          hidden: chat.hidden,
          deliveredUpTo: chat.deliveredUpTo,
          readUpTo: chat.readUpTo,
          seenUpTo: chat.seenUpTo,
        ),
      );
    }
    final lines = old?.lines ?? const [];
    if (!identical(lines, chat.lines)) {
      // Nearly always only the end is new.
      var same = 0;
      while (same < lines.length &&
          same < chat.lines.length &&
          identical(lines[same], chat.lines[same])) {
        same++;
      }
      final rest = Set<ChatLine>.identity()..addAll(lines.skip(same));
      for (final line in chat.lines.skip(same)) {
        if (!rest.contains(line)) put(lineTable, _line(chat.id, line));
      }
    }
    if (!identical(old?.facts, chat.facts)) {
      for (final MapEntry(key: event, value: decision) in chat.facts.entries) {
        if (identical(old?.facts[event], decision)) continue;
        put(
          factTable,
          FactRow(
            eventId: event,
            chatId: chat.id,
            decision: jsonEncode(decision),
          ),
        );
      }
    }
  }

  static LineRow _line(String chatId, ChatLine line) => LineRow(
    id: line.id,
    chatId: chatId,
    mine: line.mine,
    at: line.at.microsecondsSinceEpoch,
    eventId: line.eventId,
    seq: line.seq,
    words: line.text,
    noteId: line.note?.noteId,
    seconds: line.note?.durationS,
    state: line.state,
  );
}
