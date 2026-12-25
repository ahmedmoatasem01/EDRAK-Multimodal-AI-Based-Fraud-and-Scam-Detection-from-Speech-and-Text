// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'phone_database.dart';

// ignore_for_file: type=lint
class $ChatTableTable extends ChatTable
    with TableInfo<$ChatTableTable, ChatRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChatTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _currentMeta = const VerificationMeta(
    'current',
  );
  @override
  late final GeneratedColumn<String> current = GeneratedColumn<String>(
    'current',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _hiddenMeta = const VerificationMeta('hidden');
  @override
  late final GeneratedColumn<bool> hidden = GeneratedColumn<bool>(
    'hidden',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("hidden" IN (0, 1))',
    ),
  );
  static const VerificationMeta _deliveredUpToMeta = const VerificationMeta(
    'deliveredUpTo',
  );
  @override
  late final GeneratedColumn<int> deliveredUpTo = GeneratedColumn<int>(
    'delivered_up_to',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _readUpToMeta = const VerificationMeta(
    'readUpTo',
  );
  @override
  late final GeneratedColumn<int> readUpTo = GeneratedColumn<int>(
    'read_up_to',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seenUpToMeta = const VerificationMeta(
    'seenUpTo',
  );
  @override
  late final GeneratedColumn<int> seenUpTo = GeneratedColumn<int>(
    'seen_up_to',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    accountId,
    current,
    hidden,
    deliveredUpTo,
    readUpTo,
    seenUpTo,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chats';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChatRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    }
    if (data.containsKey('current')) {
      context.handle(
        _currentMeta,
        current.isAcceptableOrUnknown(data['current']!, _currentMeta),
      );
    }
    if (data.containsKey('hidden')) {
      context.handle(
        _hiddenMeta,
        hidden.isAcceptableOrUnknown(data['hidden']!, _hiddenMeta),
      );
    } else if (isInserting) {
      context.missing(_hiddenMeta);
    }
    if (data.containsKey('delivered_up_to')) {
      context.handle(
        _deliveredUpToMeta,
        deliveredUpTo.isAcceptableOrUnknown(
          data['delivered_up_to']!,
          _deliveredUpToMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_deliveredUpToMeta);
    }
    if (data.containsKey('read_up_to')) {
      context.handle(
        _readUpToMeta,
        readUpTo.isAcceptableOrUnknown(data['read_up_to']!, _readUpToMeta),
      );
    } else if (isInserting) {
      context.missing(_readUpToMeta);
    }
    if (data.containsKey('seen_up_to')) {
      context.handle(
        _seenUpToMeta,
        seenUpTo.isAcceptableOrUnknown(data['seen_up_to']!, _seenUpToMeta),
      );
    } else if (isInserting) {
      context.missing(_seenUpToMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ChatRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChatRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      ),
      current: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}current'],
      ),
      hidden: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}hidden'],
      )!,
      deliveredUpTo: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delivered_up_to'],
      )!,
      readUpTo: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}read_up_to'],
      )!,
      seenUpTo: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seen_up_to'],
      )!,
    );
  }

  @override
  $ChatTableTable createAlias(String alias) {
    return $ChatTableTable(attachedDatabase, alias);
  }
}

class ChatRow extends DataClass implements Insertable<ChatRow> {
  final String id;
  final String? accountId;
  final String? current;
  final bool hidden;
  final int deliveredUpTo;
  final int readUpTo;
  final int seenUpTo;
  const ChatRow({
    required this.id,
    this.accountId,
    this.current,
    required this.hidden,
    required this.deliveredUpTo,
    required this.readUpTo,
    required this.seenUpTo,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || accountId != null) {
      map['account_id'] = Variable<String>(accountId);
    }
    if (!nullToAbsent || current != null) {
      map['current'] = Variable<String>(current);
    }
    map['hidden'] = Variable<bool>(hidden);
    map['delivered_up_to'] = Variable<int>(deliveredUpTo);
    map['read_up_to'] = Variable<int>(readUpTo);
    map['seen_up_to'] = Variable<int>(seenUpTo);
    return map;
  }

  ChatTableCompanion toCompanion(bool nullToAbsent) {
    return ChatTableCompanion(
      id: Value(id),
      accountId: accountId == null && nullToAbsent
          ? const Value.absent()
          : Value(accountId),
      current: current == null && nullToAbsent
          ? const Value.absent()
          : Value(current),
      hidden: Value(hidden),
      deliveredUpTo: Value(deliveredUpTo),
      readUpTo: Value(readUpTo),
      seenUpTo: Value(seenUpTo),
    );
  }

  factory ChatRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChatRow(
      id: serializer.fromJson<String>(json['id']),
      accountId: serializer.fromJson<String?>(json['accountId']),
      current: serializer.fromJson<String?>(json['current']),
      hidden: serializer.fromJson<bool>(json['hidden']),
      deliveredUpTo: serializer.fromJson<int>(json['deliveredUpTo']),
      readUpTo: serializer.fromJson<int>(json['readUpTo']),
      seenUpTo: serializer.fromJson<int>(json['seenUpTo']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'accountId': serializer.toJson<String?>(accountId),
      'current': serializer.toJson<String?>(current),
      'hidden': serializer.toJson<bool>(hidden),
      'deliveredUpTo': serializer.toJson<int>(deliveredUpTo),
      'readUpTo': serializer.toJson<int>(readUpTo),
      'seenUpTo': serializer.toJson<int>(seenUpTo),
    };
  }

  ChatRow copyWith({
    String? id,
    Value<String?> accountId = const Value.absent(),
    Value<String?> current = const Value.absent(),
    bool? hidden,
    int? deliveredUpTo,
    int? readUpTo,
    int? seenUpTo,
  }) => ChatRow(
    id: id ?? this.id,
    accountId: accountId.present ? accountId.value : this.accountId,
    current: current.present ? current.value : this.current,
    hidden: hidden ?? this.hidden,
    deliveredUpTo: deliveredUpTo ?? this.deliveredUpTo,
    readUpTo: readUpTo ?? this.readUpTo,
    seenUpTo: seenUpTo ?? this.seenUpTo,
  );
  ChatRow copyWithCompanion(ChatTableCompanion data) {
    return ChatRow(
      id: data.id.present ? data.id.value : this.id,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      current: data.current.present ? data.current.value : this.current,
      hidden: data.hidden.present ? data.hidden.value : this.hidden,
      deliveredUpTo: data.deliveredUpTo.present
          ? data.deliveredUpTo.value
          : this.deliveredUpTo,
      readUpTo: data.readUpTo.present ? data.readUpTo.value : this.readUpTo,
      seenUpTo: data.seenUpTo.present ? data.seenUpTo.value : this.seenUpTo,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChatRow(')
          ..write('id: $id, ')
          ..write('accountId: $accountId, ')
          ..write('current: $current, ')
          ..write('hidden: $hidden, ')
          ..write('deliveredUpTo: $deliveredUpTo, ')
          ..write('readUpTo: $readUpTo, ')
          ..write('seenUpTo: $seenUpTo')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    accountId,
    current,
    hidden,
    deliveredUpTo,
    readUpTo,
    seenUpTo,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChatRow &&
          other.id == this.id &&
          other.accountId == this.accountId &&
          other.current == this.current &&
          other.hidden == this.hidden &&
          other.deliveredUpTo == this.deliveredUpTo &&
          other.readUpTo == this.readUpTo &&
          other.seenUpTo == this.seenUpTo);
}

class ChatTableCompanion extends UpdateCompanion<ChatRow> {
  final Value<String> id;
  final Value<String?> accountId;
  final Value<String?> current;
  final Value<bool> hidden;
  final Value<int> deliveredUpTo;
  final Value<int> readUpTo;
  final Value<int> seenUpTo;
  final Value<int> rowid;
  const ChatTableCompanion({
    this.id = const Value.absent(),
    this.accountId = const Value.absent(),
    this.current = const Value.absent(),
    this.hidden = const Value.absent(),
    this.deliveredUpTo = const Value.absent(),
    this.readUpTo = const Value.absent(),
    this.seenUpTo = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChatTableCompanion.insert({
    required String id,
    this.accountId = const Value.absent(),
    this.current = const Value.absent(),
    required bool hidden,
    required int deliveredUpTo,
    required int readUpTo,
    required int seenUpTo,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       hidden = Value(hidden),
       deliveredUpTo = Value(deliveredUpTo),
       readUpTo = Value(readUpTo),
       seenUpTo = Value(seenUpTo);
  static Insertable<ChatRow> custom({
    Expression<String>? id,
    Expression<String>? accountId,
    Expression<String>? current,
    Expression<bool>? hidden,
    Expression<int>? deliveredUpTo,
    Expression<int>? readUpTo,
    Expression<int>? seenUpTo,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (accountId != null) 'account_id': accountId,
      if (current != null) 'current': current,
      if (hidden != null) 'hidden': hidden,
      if (deliveredUpTo != null) 'delivered_up_to': deliveredUpTo,
      if (readUpTo != null) 'read_up_to': readUpTo,
      if (seenUpTo != null) 'seen_up_to': seenUpTo,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChatTableCompanion copyWith({
    Value<String>? id,
    Value<String?>? accountId,
    Value<String?>? current,
    Value<bool>? hidden,
    Value<int>? deliveredUpTo,
    Value<int>? readUpTo,
    Value<int>? seenUpTo,
    Value<int>? rowid,
  }) {
    return ChatTableCompanion(
      id: id ?? this.id,
      accountId: accountId ?? this.accountId,
      current: current ?? this.current,
      hidden: hidden ?? this.hidden,
      deliveredUpTo: deliveredUpTo ?? this.deliveredUpTo,
      readUpTo: readUpTo ?? this.readUpTo,
      seenUpTo: seenUpTo ?? this.seenUpTo,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (current.present) {
      map['current'] = Variable<String>(current.value);
    }
    if (hidden.present) {
      map['hidden'] = Variable<bool>(hidden.value);
    }
    if (deliveredUpTo.present) {
      map['delivered_up_to'] = Variable<int>(deliveredUpTo.value);
    }
    if (readUpTo.present) {
      map['read_up_to'] = Variable<int>(readUpTo.value);
    }
    if (seenUpTo.present) {
      map['seen_up_to'] = Variable<int>(seenUpTo.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChatTableCompanion(')
          ..write('id: $id, ')
          ..write('accountId: $accountId, ')
          ..write('current: $current, ')
          ..write('hidden: $hidden, ')
          ..write('deliveredUpTo: $deliveredUpTo, ')
          ..write('readUpTo: $readUpTo, ')
          ..write('seenUpTo: $seenUpTo, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LineTableTable extends LineTable
    with TableInfo<$LineTableTable, LineRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LineTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chatIdMeta = const VerificationMeta('chatId');
  @override
  late final GeneratedColumn<String> chatId = GeneratedColumn<String>(
    'chat_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mineMeta = const VerificationMeta('mine');
  @override
  late final GeneratedColumn<bool> mine = GeneratedColumn<bool>(
    'mine',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("mine" IN (0, 1))',
    ),
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<int> at = GeneratedColumn<int>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _eventIdMeta = const VerificationMeta(
    'eventId',
  );
  @override
  late final GeneratedColumn<String> eventId = GeneratedColumn<String>(
    'event_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  @override
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wordsMeta = const VerificationMeta('words');
  @override
  late final GeneratedColumn<String> words = GeneratedColumn<String>(
    'words',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _noteIdMeta = const VerificationMeta('noteId');
  @override
  late final GeneratedColumn<String> noteId = GeneratedColumn<String>(
    'note_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _secondsMeta = const VerificationMeta(
    'seconds',
  );
  @override
  late final GeneratedColumn<double> seconds = GeneratedColumn<double>(
    'seconds',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<LineState, String> state =
      GeneratedColumn<String>(
        'state',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<LineState>($LineTableTable.$converterstate);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    chatId,
    mine,
    at,
    eventId,
    seq,
    words,
    noteId,
    seconds,
    state,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'lines';
  @override
  VerificationContext validateIntegrity(
    Insertable<LineRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('chat_id')) {
      context.handle(
        _chatIdMeta,
        chatId.isAcceptableOrUnknown(data['chat_id']!, _chatIdMeta),
      );
    } else if (isInserting) {
      context.missing(_chatIdMeta);
    }
    if (data.containsKey('mine')) {
      context.handle(
        _mineMeta,
        mine.isAcceptableOrUnknown(data['mine']!, _mineMeta),
      );
    } else if (isInserting) {
      context.missing(_mineMeta);
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    if (data.containsKey('event_id')) {
      context.handle(
        _eventIdMeta,
        eventId.isAcceptableOrUnknown(data['event_id']!, _eventIdMeta),
      );
    }
    if (data.containsKey('seq')) {
      context.handle(
        _seqMeta,
        seq.isAcceptableOrUnknown(data['seq']!, _seqMeta),
      );
    }
    if (data.containsKey('words')) {
      context.handle(
        _wordsMeta,
        words.isAcceptableOrUnknown(data['words']!, _wordsMeta),
      );
    }
    if (data.containsKey('note_id')) {
      context.handle(
        _noteIdMeta,
        noteId.isAcceptableOrUnknown(data['note_id']!, _noteIdMeta),
      );
    }
    if (data.containsKey('seconds')) {
      context.handle(
        _secondsMeta,
        seconds.isAcceptableOrUnknown(data['seconds']!, _secondsMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LineRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LineRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      chatId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chat_id'],
      )!,
      mine: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}mine'],
      )!,
      at: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}at'],
      )!,
      eventId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}event_id'],
      ),
      seq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seq'],
      ),
      words: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}words'],
      ),
      noteId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note_id'],
      ),
      seconds: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}seconds'],
      ),
      state: $LineTableTable.$converterstate.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}state'],
        )!,
      ),
    );
  }

  @override
  $LineTableTable createAlias(String alias) {
    return $LineTableTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<LineState, String, String> $converterstate =
      const EnumNameConverter<LineState>(LineState.values);
}

class LineRow extends DataClass implements Insertable<LineRow> {
  final String id;
  final String chatId;
  final bool mine;

  /// In microseconds, UTC.
  final int at;
  final String? eventId;
  final int? seq;
  final String? words;
  final String? noteId;
  final double? seconds;
  final LineState state;
  const LineRow({
    required this.id,
    required this.chatId,
    required this.mine,
    required this.at,
    this.eventId,
    this.seq,
    this.words,
    this.noteId,
    this.seconds,
    required this.state,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['chat_id'] = Variable<String>(chatId);
    map['mine'] = Variable<bool>(mine);
    map['at'] = Variable<int>(at);
    if (!nullToAbsent || eventId != null) {
      map['event_id'] = Variable<String>(eventId);
    }
    if (!nullToAbsent || seq != null) {
      map['seq'] = Variable<int>(seq);
    }
    if (!nullToAbsent || words != null) {
      map['words'] = Variable<String>(words);
    }
    if (!nullToAbsent || noteId != null) {
      map['note_id'] = Variable<String>(noteId);
    }
    if (!nullToAbsent || seconds != null) {
      map['seconds'] = Variable<double>(seconds);
    }
    {
      map['state'] = Variable<String>(
        $LineTableTable.$converterstate.toSql(state),
      );
    }
    return map;
  }

  LineTableCompanion toCompanion(bool nullToAbsent) {
    return LineTableCompanion(
      id: Value(id),
      chatId: Value(chatId),
      mine: Value(mine),
      at: Value(at),
      eventId: eventId == null && nullToAbsent
          ? const Value.absent()
          : Value(eventId),
      seq: seq == null && nullToAbsent ? const Value.absent() : Value(seq),
      words: words == null && nullToAbsent
          ? const Value.absent()
          : Value(words),
      noteId: noteId == null && nullToAbsent
          ? const Value.absent()
          : Value(noteId),
      seconds: seconds == null && nullToAbsent
          ? const Value.absent()
          : Value(seconds),
      state: Value(state),
    );
  }

  factory LineRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LineRow(
      id: serializer.fromJson<String>(json['id']),
      chatId: serializer.fromJson<String>(json['chatId']),
      mine: serializer.fromJson<bool>(json['mine']),
      at: serializer.fromJson<int>(json['at']),
      eventId: serializer.fromJson<String?>(json['eventId']),
      seq: serializer.fromJson<int?>(json['seq']),
      words: serializer.fromJson<String?>(json['words']),
      noteId: serializer.fromJson<String?>(json['noteId']),
      seconds: serializer.fromJson<double?>(json['seconds']),
      state: $LineTableTable.$converterstate.fromJson(
        serializer.fromJson<String>(json['state']),
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'chatId': serializer.toJson<String>(chatId),
      'mine': serializer.toJson<bool>(mine),
      'at': serializer.toJson<int>(at),
      'eventId': serializer.toJson<String?>(eventId),
      'seq': serializer.toJson<int?>(seq),
      'words': serializer.toJson<String?>(words),
      'noteId': serializer.toJson<String?>(noteId),
      'seconds': serializer.toJson<double?>(seconds),
      'state': serializer.toJson<String>(
        $LineTableTable.$converterstate.toJson(state),
      ),
    };
  }

  LineRow copyWith({
    String? id,
    String? chatId,
    bool? mine,
    int? at,
    Value<String?> eventId = const Value.absent(),
    Value<int?> seq = const Value.absent(),
    Value<String?> words = const Value.absent(),
    Value<String?> noteId = const Value.absent(),
    Value<double?> seconds = const Value.absent(),
    LineState? state,
  }) => LineRow(
    id: id ?? this.id,
    chatId: chatId ?? this.chatId,
    mine: mine ?? this.mine,
    at: at ?? this.at,
    eventId: eventId.present ? eventId.value : this.eventId,
    seq: seq.present ? seq.value : this.seq,
    words: words.present ? words.value : this.words,
    noteId: noteId.present ? noteId.value : this.noteId,
    seconds: seconds.present ? seconds.value : this.seconds,
    state: state ?? this.state,
  );
  LineRow copyWithCompanion(LineTableCompanion data) {
    return LineRow(
      id: data.id.present ? data.id.value : this.id,
      chatId: data.chatId.present ? data.chatId.value : this.chatId,
      mine: data.mine.present ? data.mine.value : this.mine,
      at: data.at.present ? data.at.value : this.at,
      eventId: data.eventId.present ? data.eventId.value : this.eventId,
      seq: data.seq.present ? data.seq.value : this.seq,
      words: data.words.present ? data.words.value : this.words,
      noteId: data.noteId.present ? data.noteId.value : this.noteId,
      seconds: data.seconds.present ? data.seconds.value : this.seconds,
      state: data.state.present ? data.state.value : this.state,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LineRow(')
          ..write('id: $id, ')
          ..write('chatId: $chatId, ')
          ..write('mine: $mine, ')
          ..write('at: $at, ')
          ..write('eventId: $eventId, ')
          ..write('seq: $seq, ')
          ..write('words: $words, ')
          ..write('noteId: $noteId, ')
          ..write('seconds: $seconds, ')
          ..write('state: $state')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    chatId,
    mine,
    at,
    eventId,
    seq,
    words,
    noteId,
    seconds,
    state,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LineRow &&
          other.id == this.id &&
          other.chatId == this.chatId &&
          other.mine == this.mine &&
          other.at == this.at &&
          other.eventId == this.eventId &&
          other.seq == this.seq &&
          other.words == this.words &&
          other.noteId == this.noteId &&
          other.seconds == this.seconds &&
          other.state == this.state);
}

class LineTableCompanion extends UpdateCompanion<LineRow> {
  final Value<String> id;
  final Value<String> chatId;
  final Value<bool> mine;
  final Value<int> at;
  final Value<String?> eventId;
  final Value<int?> seq;
  final Value<String?> words;
  final Value<String?> noteId;
  final Value<double?> seconds;
  final Value<LineState> state;
  final Value<int> rowid;
  const LineTableCompanion({
    this.id = const Value.absent(),
    this.chatId = const Value.absent(),
    this.mine = const Value.absent(),
    this.at = const Value.absent(),
    this.eventId = const Value.absent(),
    this.seq = const Value.absent(),
    this.words = const Value.absent(),
    this.noteId = const Value.absent(),
    this.seconds = const Value.absent(),
    this.state = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LineTableCompanion.insert({
    required String id,
    required String chatId,
    required bool mine,
    required int at,
    this.eventId = const Value.absent(),
    this.seq = const Value.absent(),
    this.words = const Value.absent(),
    this.noteId = const Value.absent(),
    this.seconds = const Value.absent(),
    required LineState state,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       chatId = Value(chatId),
       mine = Value(mine),
       at = Value(at),
       state = Value(state);
  static Insertable<LineRow> custom({
    Expression<String>? id,
    Expression<String>? chatId,
    Expression<bool>? mine,
    Expression<int>? at,
    Expression<String>? eventId,
    Expression<int>? seq,
    Expression<String>? words,
    Expression<String>? noteId,
    Expression<double>? seconds,
    Expression<String>? state,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (chatId != null) 'chat_id': chatId,
      if (mine != null) 'mine': mine,
      if (at != null) 'at': at,
      if (eventId != null) 'event_id': eventId,
      if (seq != null) 'seq': seq,
      if (words != null) 'words': words,
      if (noteId != null) 'note_id': noteId,
      if (seconds != null) 'seconds': seconds,
      if (state != null) 'state': state,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LineTableCompanion copyWith({
    Value<String>? id,
    Value<String>? chatId,
    Value<bool>? mine,
    Value<int>? at,
    Value<String?>? eventId,
    Value<int?>? seq,
    Value<String?>? words,
    Value<String?>? noteId,
    Value<double?>? seconds,
    Value<LineState>? state,
    Value<int>? rowid,
  }) {
    return LineTableCompanion(
      id: id ?? this.id,
      chatId: chatId ?? this.chatId,
      mine: mine ?? this.mine,
      at: at ?? this.at,
      eventId: eventId ?? this.eventId,
      seq: seq ?? this.seq,
      words: words ?? this.words,
      noteId: noteId ?? this.noteId,
      seconds: seconds ?? this.seconds,
      state: state ?? this.state,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (chatId.present) {
      map['chat_id'] = Variable<String>(chatId.value);
    }
    if (mine.present) {
      map['mine'] = Variable<bool>(mine.value);
    }
    if (at.present) {
      map['at'] = Variable<int>(at.value);
    }
    if (eventId.present) {
      map['event_id'] = Variable<String>(eventId.value);
    }
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (words.present) {
      map['words'] = Variable<String>(words.value);
    }
    if (noteId.present) {
      map['note_id'] = Variable<String>(noteId.value);
    }
    if (seconds.present) {
      map['seconds'] = Variable<double>(seconds.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(
        $LineTableTable.$converterstate.toSql(state.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LineTableCompanion(')
          ..write('id: $id, ')
          ..write('chatId: $chatId, ')
          ..write('mine: $mine, ')
          ..write('at: $at, ')
          ..write('eventId: $eventId, ')
          ..write('seq: $seq, ')
          ..write('words: $words, ')
          ..write('noteId: $noteId, ')
          ..write('seconds: $seconds, ')
          ..write('state: $state, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $FactTableTable extends FactTable
    with TableInfo<$FactTableTable, FactRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FactTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _eventIdMeta = const VerificationMeta(
    'eventId',
  );
  @override
  late final GeneratedColumn<String> eventId = GeneratedColumn<String>(
    'event_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chatIdMeta = const VerificationMeta('chatId');
  @override
  late final GeneratedColumn<String> chatId = GeneratedColumn<String>(
    'chat_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _decisionMeta = const VerificationMeta(
    'decision',
  );
  @override
  late final GeneratedColumn<String> decision = GeneratedColumn<String>(
    'decision',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [eventId, chatId, decision];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'facts';
  @override
  VerificationContext validateIntegrity(
    Insertable<FactRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('event_id')) {
      context.handle(
        _eventIdMeta,
        eventId.isAcceptableOrUnknown(data['event_id']!, _eventIdMeta),
      );
    } else if (isInserting) {
      context.missing(_eventIdMeta);
    }
    if (data.containsKey('chat_id')) {
      context.handle(
        _chatIdMeta,
        chatId.isAcceptableOrUnknown(data['chat_id']!, _chatIdMeta),
      );
    } else if (isInserting) {
      context.missing(_chatIdMeta);
    }
    if (data.containsKey('decision')) {
      context.handle(
        _decisionMeta,
        decision.isAcceptableOrUnknown(data['decision']!, _decisionMeta),
      );
    } else if (isInserting) {
      context.missing(_decisionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {eventId};
  @override
  FactRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FactRow(
      eventId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}event_id'],
      )!,
      chatId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chat_id'],
      )!,
      decision: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}decision'],
      )!,
    );
  }

  @override
  $FactTableTable createAlias(String alias) {
    return $FactTableTable(attachedDatabase, alias);
  }
}

class FactRow extends DataClass implements Insertable<FactRow> {
  final String eventId;
  final String chatId;
  final String decision;
  const FactRow({
    required this.eventId,
    required this.chatId,
    required this.decision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['event_id'] = Variable<String>(eventId);
    map['chat_id'] = Variable<String>(chatId);
    map['decision'] = Variable<String>(decision);
    return map;
  }

  FactTableCompanion toCompanion(bool nullToAbsent) {
    return FactTableCompanion(
      eventId: Value(eventId),
      chatId: Value(chatId),
      decision: Value(decision),
    );
  }

  factory FactRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FactRow(
      eventId: serializer.fromJson<String>(json['eventId']),
      chatId: serializer.fromJson<String>(json['chatId']),
      decision: serializer.fromJson<String>(json['decision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'eventId': serializer.toJson<String>(eventId),
      'chatId': serializer.toJson<String>(chatId),
      'decision': serializer.toJson<String>(decision),
    };
  }

  FactRow copyWith({String? eventId, String? chatId, String? decision}) =>
      FactRow(
        eventId: eventId ?? this.eventId,
        chatId: chatId ?? this.chatId,
        decision: decision ?? this.decision,
      );
  FactRow copyWithCompanion(FactTableCompanion data) {
    return FactRow(
      eventId: data.eventId.present ? data.eventId.value : this.eventId,
      chatId: data.chatId.present ? data.chatId.value : this.chatId,
      decision: data.decision.present ? data.decision.value : this.decision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FactRow(')
          ..write('eventId: $eventId, ')
          ..write('chatId: $chatId, ')
          ..write('decision: $decision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(eventId, chatId, decision);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FactRow &&
          other.eventId == this.eventId &&
          other.chatId == this.chatId &&
          other.decision == this.decision);
}

class FactTableCompanion extends UpdateCompanion<FactRow> {
  final Value<String> eventId;
  final Value<String> chatId;
  final Value<String> decision;
  final Value<int> rowid;
  const FactTableCompanion({
    this.eventId = const Value.absent(),
    this.chatId = const Value.absent(),
    this.decision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  FactTableCompanion.insert({
    required String eventId,
    required String chatId,
    required String decision,
    this.rowid = const Value.absent(),
  }) : eventId = Value(eventId),
       chatId = Value(chatId),
       decision = Value(decision);
  static Insertable<FactRow> custom({
    Expression<String>? eventId,
    Expression<String>? chatId,
    Expression<String>? decision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (eventId != null) 'event_id': eventId,
      if (chatId != null) 'chat_id': chatId,
      if (decision != null) 'decision': decision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  FactTableCompanion copyWith({
    Value<String>? eventId,
    Value<String>? chatId,
    Value<String>? decision,
    Value<int>? rowid,
  }) {
    return FactTableCompanion(
      eventId: eventId ?? this.eventId,
      chatId: chatId ?? this.chatId,
      decision: decision ?? this.decision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (eventId.present) {
      map['event_id'] = Variable<String>(eventId.value);
    }
    if (chatId.present) {
      map['chat_id'] = Variable<String>(chatId.value);
    }
    if (decision.present) {
      map['decision'] = Variable<String>(decision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FactTableCompanion(')
          ..write('eventId: $eventId, ')
          ..write('chatId: $chatId, ')
          ..write('decision: $decision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PersonTableTable extends PersonTable
    with TableInfo<$PersonTableTable, PersonRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PersonTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contactMeta = const VerificationMeta(
    'contact',
  );
  @override
  late final GeneratedColumn<String> contact = GeneratedColumn<String>(
    'contact',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [accountId, contact];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'people';
  @override
  VerificationContext validateIntegrity(
    Insertable<PersonRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('contact')) {
      context.handle(
        _contactMeta,
        contact.isAcceptableOrUnknown(data['contact']!, _contactMeta),
      );
    } else if (isInserting) {
      context.missing(_contactMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {accountId};
  @override
  PersonRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PersonRow(
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      contact: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}contact'],
      )!,
    );
  }

  @override
  $PersonTableTable createAlias(String alias) {
    return $PersonTableTable(attachedDatabase, alias);
  }
}

class PersonRow extends DataClass implements Insertable<PersonRow> {
  final String accountId;
  final String contact;
  const PersonRow({required this.accountId, required this.contact});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['account_id'] = Variable<String>(accountId);
    map['contact'] = Variable<String>(contact);
    return map;
  }

  PersonTableCompanion toCompanion(bool nullToAbsent) {
    return PersonTableCompanion(
      accountId: Value(accountId),
      contact: Value(contact),
    );
  }

  factory PersonRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PersonRow(
      accountId: serializer.fromJson<String>(json['accountId']),
      contact: serializer.fromJson<String>(json['contact']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'accountId': serializer.toJson<String>(accountId),
      'contact': serializer.toJson<String>(contact),
    };
  }

  PersonRow copyWith({String? accountId, String? contact}) => PersonRow(
    accountId: accountId ?? this.accountId,
    contact: contact ?? this.contact,
  );
  PersonRow copyWithCompanion(PersonTableCompanion data) {
    return PersonRow(
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      contact: data.contact.present ? data.contact.value : this.contact,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PersonRow(')
          ..write('accountId: $accountId, ')
          ..write('contact: $contact')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(accountId, contact);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PersonRow &&
          other.accountId == this.accountId &&
          other.contact == this.contact);
}

class PersonTableCompanion extends UpdateCompanion<PersonRow> {
  final Value<String> accountId;
  final Value<String> contact;
  final Value<int> rowid;
  const PersonTableCompanion({
    this.accountId = const Value.absent(),
    this.contact = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PersonTableCompanion.insert({
    required String accountId,
    required String contact,
    this.rowid = const Value.absent(),
  }) : accountId = Value(accountId),
       contact = Value(contact);
  static Insertable<PersonRow> custom({
    Expression<String>? accountId,
    Expression<String>? contact,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (accountId != null) 'account_id': accountId,
      if (contact != null) 'contact': contact,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PersonTableCompanion copyWith({
    Value<String>? accountId,
    Value<String>? contact,
    Value<int>? rowid,
  }) {
    return PersonTableCompanion(
      accountId: accountId ?? this.accountId,
      contact: contact ?? this.contact,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (contact.present) {
      map['contact'] = Variable<String>(contact.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PersonTableCompanion(')
          ..write('accountId: $accountId, ')
          ..write('contact: $contact, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CallTableTable extends CallTable
    with TableInfo<$CallTableTable, CallRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CallTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _callIdMeta = const VerificationMeta('callId');
  @override
  late final GeneratedColumn<String> callId = GeneratedColumn<String>(
    'call_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _itemMeta = const VerificationMeta('item');
  @override
  late final GeneratedColumn<String> item = GeneratedColumn<String>(
    'item',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [callId, item];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'calls';
  @override
  VerificationContext validateIntegrity(
    Insertable<CallRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('call_id')) {
      context.handle(
        _callIdMeta,
        callId.isAcceptableOrUnknown(data['call_id']!, _callIdMeta),
      );
    } else if (isInserting) {
      context.missing(_callIdMeta);
    }
    if (data.containsKey('item')) {
      context.handle(
        _itemMeta,
        item.isAcceptableOrUnknown(data['item']!, _itemMeta),
      );
    } else if (isInserting) {
      context.missing(_itemMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {callId};
  @override
  CallRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CallRow(
      callId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}call_id'],
      )!,
      item: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}item'],
      )!,
    );
  }

  @override
  $CallTableTable createAlias(String alias) {
    return $CallTableTable(attachedDatabase, alias);
  }
}

class CallRow extends DataClass implements Insertable<CallRow> {
  final String callId;
  final String item;
  const CallRow({required this.callId, required this.item});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['call_id'] = Variable<String>(callId);
    map['item'] = Variable<String>(item);
    return map;
  }

  CallTableCompanion toCompanion(bool nullToAbsent) {
    return CallTableCompanion(callId: Value(callId), item: Value(item));
  }

  factory CallRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CallRow(
      callId: serializer.fromJson<String>(json['callId']),
      item: serializer.fromJson<String>(json['item']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'callId': serializer.toJson<String>(callId),
      'item': serializer.toJson<String>(item),
    };
  }

  CallRow copyWith({String? callId, String? item}) =>
      CallRow(callId: callId ?? this.callId, item: item ?? this.item);
  CallRow copyWithCompanion(CallTableCompanion data) {
    return CallRow(
      callId: data.callId.present ? data.callId.value : this.callId,
      item: data.item.present ? data.item.value : this.item,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CallRow(')
          ..write('callId: $callId, ')
          ..write('item: $item')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(callId, item);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CallRow &&
          other.callId == this.callId &&
          other.item == this.item);
}

class CallTableCompanion extends UpdateCompanion<CallRow> {
  final Value<String> callId;
  final Value<String> item;
  final Value<int> rowid;
  const CallTableCompanion({
    this.callId = const Value.absent(),
    this.item = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CallTableCompanion.insert({
    required String callId,
    required String item,
    this.rowid = const Value.absent(),
  }) : callId = Value(callId),
       item = Value(item);
  static Insertable<CallRow> custom({
    Expression<String>? callId,
    Expression<String>? item,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (callId != null) 'call_id': callId,
      if (item != null) 'item': item,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CallTableCompanion copyWith({
    Value<String>? callId,
    Value<String>? item,
    Value<int>? rowid,
  }) {
    return CallTableCompanion(
      callId: callId ?? this.callId,
      item: item ?? this.item,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (callId.present) {
      map['call_id'] = Variable<String>(callId.value);
    }
    if (item.present) {
      map['item'] = Variable<String>(item.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CallTableCompanion(')
          ..write('callId: $callId, ')
          ..write('item: $item, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AlertTableTable extends AlertTable
    with TableInfo<$AlertTableTable, AlertRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AlertTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _placeMeta = const VerificationMeta('place');
  @override
  late final GeneratedColumn<int> place = GeneratedColumn<int>(
    'place',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _decisionMeta = const VerificationMeta(
    'decision',
  );
  @override
  late final GeneratedColumn<String> decision = GeneratedColumn<String>(
    'decision',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seenMeta = const VerificationMeta('seen');
  @override
  late final GeneratedColumn<bool> seen = GeneratedColumn<bool>(
    'seen',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("seen" IN (0, 1))',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [place, id, decision, seen];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'alerts';
  @override
  VerificationContext validateIntegrity(
    Insertable<AlertRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('place')) {
      context.handle(
        _placeMeta,
        place.isAcceptableOrUnknown(data['place']!, _placeMeta),
      );
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('decision')) {
      context.handle(
        _decisionMeta,
        decision.isAcceptableOrUnknown(data['decision']!, _decisionMeta),
      );
    } else if (isInserting) {
      context.missing(_decisionMeta);
    }
    if (data.containsKey('seen')) {
      context.handle(
        _seenMeta,
        seen.isAcceptableOrUnknown(data['seen']!, _seenMeta),
      );
    } else if (isInserting) {
      context.missing(_seenMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {place};
  @override
  AlertRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AlertRow(
      place: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}place'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      decision: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}decision'],
      )!,
      seen: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}seen'],
      )!,
    );
  }

  @override
  $AlertTableTable createAlias(String alias) {
    return $AlertTableTable(attachedDatabase, alias);
  }
}

class AlertRow extends DataClass implements Insertable<AlertRow> {
  /// Grows with every new one.
  final int place;
  final String id;
  final String decision;
  final bool seen;
  const AlertRow({
    required this.place,
    required this.id,
    required this.decision,
    required this.seen,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['place'] = Variable<int>(place);
    map['id'] = Variable<String>(id);
    map['decision'] = Variable<String>(decision);
    map['seen'] = Variable<bool>(seen);
    return map;
  }

  AlertTableCompanion toCompanion(bool nullToAbsent) {
    return AlertTableCompanion(
      place: Value(place),
      id: Value(id),
      decision: Value(decision),
      seen: Value(seen),
    );
  }

  factory AlertRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AlertRow(
      place: serializer.fromJson<int>(json['place']),
      id: serializer.fromJson<String>(json['id']),
      decision: serializer.fromJson<String>(json['decision']),
      seen: serializer.fromJson<bool>(json['seen']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'place': serializer.toJson<int>(place),
      'id': serializer.toJson<String>(id),
      'decision': serializer.toJson<String>(decision),
      'seen': serializer.toJson<bool>(seen),
    };
  }

  AlertRow copyWith({int? place, String? id, String? decision, bool? seen}) =>
      AlertRow(
        place: place ?? this.place,
        id: id ?? this.id,
        decision: decision ?? this.decision,
        seen: seen ?? this.seen,
      );
  AlertRow copyWithCompanion(AlertTableCompanion data) {
    return AlertRow(
      place: data.place.present ? data.place.value : this.place,
      id: data.id.present ? data.id.value : this.id,
      decision: data.decision.present ? data.decision.value : this.decision,
      seen: data.seen.present ? data.seen.value : this.seen,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AlertRow(')
          ..write('place: $place, ')
          ..write('id: $id, ')
          ..write('decision: $decision, ')
          ..write('seen: $seen')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(place, id, decision, seen);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AlertRow &&
          other.place == this.place &&
          other.id == this.id &&
          other.decision == this.decision &&
          other.seen == this.seen);
}

class AlertTableCompanion extends UpdateCompanion<AlertRow> {
  final Value<int> place;
  final Value<String> id;
  final Value<String> decision;
  final Value<bool> seen;
  const AlertTableCompanion({
    this.place = const Value.absent(),
    this.id = const Value.absent(),
    this.decision = const Value.absent(),
    this.seen = const Value.absent(),
  });
  AlertTableCompanion.insert({
    this.place = const Value.absent(),
    required String id,
    required String decision,
    required bool seen,
  }) : id = Value(id),
       decision = Value(decision),
       seen = Value(seen);
  static Insertable<AlertRow> custom({
    Expression<int>? place,
    Expression<String>? id,
    Expression<String>? decision,
    Expression<bool>? seen,
  }) {
    return RawValuesInsertable({
      if (place != null) 'place': place,
      if (id != null) 'id': id,
      if (decision != null) 'decision': decision,
      if (seen != null) 'seen': seen,
    });
  }

  AlertTableCompanion copyWith({
    Value<int>? place,
    Value<String>? id,
    Value<String>? decision,
    Value<bool>? seen,
  }) {
    return AlertTableCompanion(
      place: place ?? this.place,
      id: id ?? this.id,
      decision: decision ?? this.decision,
      seen: seen ?? this.seen,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (place.present) {
      map['place'] = Variable<int>(place.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (decision.present) {
      map['decision'] = Variable<String>(decision.value);
    }
    if (seen.present) {
      map['seen'] = Variable<bool>(seen.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AlertTableCompanion(')
          ..write('place: $place, ')
          ..write('id: $id, ')
          ..write('decision: $decision, ')
          ..write('seen: $seen')
          ..write(')'))
        .toString();
  }
}

class $ItemTableTable extends ItemTable
    with TableInfo<$ItemTableTable, ItemRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ItemTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<int> at = GeneratedColumn<int>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, at];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'items';
  @override
  VerificationContext validateIntegrity(
    Insertable<ItemRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ItemRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ItemRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      at: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}at'],
      )!,
    );
  }

  @override
  $ItemTableTable createAlias(String alias) {
    return $ItemTableTable(attachedDatabase, alias);
  }
}

class ItemRow extends DataClass implements Insertable<ItemRow> {
  final String id;
  final int at;
  const ItemRow({required this.id, required this.at});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['at'] = Variable<int>(at);
    return map;
  }

  ItemTableCompanion toCompanion(bool nullToAbsent) {
    return ItemTableCompanion(id: Value(id), at: Value(at));
  }

  factory ItemRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ItemRow(
      id: serializer.fromJson<String>(json['id']),
      at: serializer.fromJson<int>(json['at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'at': serializer.toJson<int>(at),
    };
  }

  ItemRow copyWith({String? id, int? at}) =>
      ItemRow(id: id ?? this.id, at: at ?? this.at);
  ItemRow copyWithCompanion(ItemTableCompanion data) {
    return ItemRow(
      id: data.id.present ? data.id.value : this.id,
      at: data.at.present ? data.at.value : this.at,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ItemRow(')
          ..write('id: $id, ')
          ..write('at: $at')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, at);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ItemRow && other.id == this.id && other.at == this.at);
}

class ItemTableCompanion extends UpdateCompanion<ItemRow> {
  final Value<String> id;
  final Value<int> at;
  final Value<int> rowid;
  const ItemTableCompanion({
    this.id = const Value.absent(),
    this.at = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ItemTableCompanion.insert({
    required String id,
    required int at,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       at = Value(at);
  static Insertable<ItemRow> custom({
    Expression<String>? id,
    Expression<int>? at,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (at != null) 'at': at,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ItemTableCompanion copyWith({
    Value<String>? id,
    Value<int>? at,
    Value<int>? rowid,
  }) {
    return ItemTableCompanion(
      id: id ?? this.id,
      at: at ?? this.at,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (at.present) {
      map['at'] = Variable<int>(at.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ItemTableCompanion(')
          ..write('id: $id, ')
          ..write('at: $at, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SoundTableTable extends SoundTable
    with TableInfo<$SoundTableTable, SoundRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SoundTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _noteIdMeta = const VerificationMeta('noteId');
  @override
  late final GeneratedColumn<String> noteId = GeneratedColumn<String>(
    'note_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _soundMeta = const VerificationMeta('sound');
  @override
  late final GeneratedColumn<Uint8List> sound = GeneratedColumn<Uint8List>(
    'sound',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _toldMeta = const VerificationMeta('told');
  @override
  late final GeneratedColumn<bool> told = GeneratedColumn<bool>(
    'told',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("told" IN (0, 1))',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [noteId, sound, told];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sounds';
  @override
  VerificationContext validateIntegrity(
    Insertable<SoundRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('note_id')) {
      context.handle(
        _noteIdMeta,
        noteId.isAcceptableOrUnknown(data['note_id']!, _noteIdMeta),
      );
    } else if (isInserting) {
      context.missing(_noteIdMeta);
    }
    if (data.containsKey('sound')) {
      context.handle(
        _soundMeta,
        sound.isAcceptableOrUnknown(data['sound']!, _soundMeta),
      );
    } else if (isInserting) {
      context.missing(_soundMeta);
    }
    if (data.containsKey('told')) {
      context.handle(
        _toldMeta,
        told.isAcceptableOrUnknown(data['told']!, _toldMeta),
      );
    } else if (isInserting) {
      context.missing(_toldMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {noteId};
  @override
  SoundRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SoundRow(
      noteId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note_id'],
      )!,
      sound: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}sound'],
      )!,
      told: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}told'],
      )!,
    );
  }

  @override
  $SoundTableTable createAlias(String alias) {
    return $SoundTableTable(attachedDatabase, alias);
  }
}

class SoundRow extends DataClass implements Insertable<SoundRow> {
  final String noteId;
  final Uint8List sound;

  /// The server knows that it is here, and needs it no more.
  final bool told;
  const SoundRow({
    required this.noteId,
    required this.sound,
    required this.told,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['note_id'] = Variable<String>(noteId);
    map['sound'] = Variable<Uint8List>(sound);
    map['told'] = Variable<bool>(told);
    return map;
  }

  SoundTableCompanion toCompanion(bool nullToAbsent) {
    return SoundTableCompanion(
      noteId: Value(noteId),
      sound: Value(sound),
      told: Value(told),
    );
  }

  factory SoundRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SoundRow(
      noteId: serializer.fromJson<String>(json['noteId']),
      sound: serializer.fromJson<Uint8List>(json['sound']),
      told: serializer.fromJson<bool>(json['told']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'noteId': serializer.toJson<String>(noteId),
      'sound': serializer.toJson<Uint8List>(sound),
      'told': serializer.toJson<bool>(told),
    };
  }

  SoundRow copyWith({String? noteId, Uint8List? sound, bool? told}) => SoundRow(
    noteId: noteId ?? this.noteId,
    sound: sound ?? this.sound,
    told: told ?? this.told,
  );
  SoundRow copyWithCompanion(SoundTableCompanion data) {
    return SoundRow(
      noteId: data.noteId.present ? data.noteId.value : this.noteId,
      sound: data.sound.present ? data.sound.value : this.sound,
      told: data.told.present ? data.told.value : this.told,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SoundRow(')
          ..write('noteId: $noteId, ')
          ..write('sound: $sound, ')
          ..write('told: $told')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(noteId, $driftBlobEquality.hash(sound), told);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SoundRow &&
          other.noteId == this.noteId &&
          $driftBlobEquality.equals(other.sound, this.sound) &&
          other.told == this.told);
}

class SoundTableCompanion extends UpdateCompanion<SoundRow> {
  final Value<String> noteId;
  final Value<Uint8List> sound;
  final Value<bool> told;
  final Value<int> rowid;
  const SoundTableCompanion({
    this.noteId = const Value.absent(),
    this.sound = const Value.absent(),
    this.told = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SoundTableCompanion.insert({
    required String noteId,
    required Uint8List sound,
    required bool told,
    this.rowid = const Value.absent(),
  }) : noteId = Value(noteId),
       sound = Value(sound),
       told = Value(told);
  static Insertable<SoundRow> custom({
    Expression<String>? noteId,
    Expression<Uint8List>? sound,
    Expression<bool>? told,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (noteId != null) 'note_id': noteId,
      if (sound != null) 'sound': sound,
      if (told != null) 'told': told,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SoundTableCompanion copyWith({
    Value<String>? noteId,
    Value<Uint8List>? sound,
    Value<bool>? told,
    Value<int>? rowid,
  }) {
    return SoundTableCompanion(
      noteId: noteId ?? this.noteId,
      sound: sound ?? this.sound,
      told: told ?? this.told,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (noteId.present) {
      map['note_id'] = Variable<String>(noteId.value);
    }
    if (sound.present) {
      map['sound'] = Variable<Uint8List>(sound.value);
    }
    if (told.present) {
      map['told'] = Variable<bool>(told.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SoundTableCompanion(')
          ..write('noteId: $noteId, ')
          ..write('sound: $sound, ')
          ..write('told: $told, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OneTableTable extends OneTable with TableInfo<$OneTableTable, OneRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OneTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [name, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ones';
  @override
  VerificationContext validateIntegrity(
    Insertable<OneRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {name};
  @override
  OneRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OneRow(
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $OneTableTable createAlias(String alias) {
    return $OneTableTable(attachedDatabase, alias);
  }
}

class OneRow extends DataClass implements Insertable<OneRow> {
  final String name;
  final String value;
  const OneRow({required this.name, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['name'] = Variable<String>(name);
    map['value'] = Variable<String>(value);
    return map;
  }

  OneTableCompanion toCompanion(bool nullToAbsent) {
    return OneTableCompanion(name: Value(name), value: Value(value));
  }

  factory OneRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OneRow(
      name: serializer.fromJson<String>(json['name']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'name': serializer.toJson<String>(name),
      'value': serializer.toJson<String>(value),
    };
  }

  OneRow copyWith({String? name, String? value}) =>
      OneRow(name: name ?? this.name, value: value ?? this.value);
  OneRow copyWithCompanion(OneTableCompanion data) {
    return OneRow(
      name: data.name.present ? data.name.value : this.name,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OneRow(')
          ..write('name: $name, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(name, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OneRow && other.name == this.name && other.value == this.value);
}

class OneTableCompanion extends UpdateCompanion<OneRow> {
  final Value<String> name;
  final Value<String> value;
  final Value<int> rowid;
  const OneTableCompanion({
    this.name = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  OneTableCompanion.insert({
    required String name,
    required String value,
    this.rowid = const Value.absent(),
  }) : name = Value(name),
       value = Value(value);
  static Insertable<OneRow> custom({
    Expression<String>? name,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (name != null) 'name': name,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  OneTableCompanion copyWith({
    Value<String>? name,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return OneTableCompanion(
      name: name ?? this.name,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OneTableCompanion(')
          ..write('name: $name, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$PhoneDatabase extends GeneratedDatabase {
  _$PhoneDatabase(QueryExecutor e) : super(e);
  $PhoneDatabaseManager get managers => $PhoneDatabaseManager(this);
  late final $ChatTableTable chatTable = $ChatTableTable(this);
  late final $LineTableTable lineTable = $LineTableTable(this);
  late final $FactTableTable factTable = $FactTableTable(this);
  late final $PersonTableTable personTable = $PersonTableTable(this);
  late final $CallTableTable callTable = $CallTableTable(this);
  late final $AlertTableTable alertTable = $AlertTableTable(this);
  late final $ItemTableTable itemTable = $ItemTableTable(this);
  late final $SoundTableTable soundTable = $SoundTableTable(this);
  late final $OneTableTable oneTable = $OneTableTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    chatTable,
    lineTable,
    factTable,
    personTable,
    callTable,
    alertTable,
    itemTable,
    soundTable,
    oneTable,
  ];
}

typedef $$ChatTableTableCreateCompanionBuilder = ChatTableCompanion Function({
  required String id,
  Value<String?> accountId,
  Value<String?> current,
  required bool hidden,
  required int deliveredUpTo,
  required int readUpTo,
  required int seenUpTo,
  Value<int> rowid,
});
typedef $$ChatTableTableUpdateCompanionBuilder = ChatTableCompanion Function({
  Value<String> id,
  Value<String?> accountId,
  Value<String?> current,
  Value<bool> hidden,
  Value<int> deliveredUpTo,
  Value<int> readUpTo,
  Value<int> seenUpTo,
  Value<int> rowid,
});

class $$ChatTableTableFilterComposer
    extends Composer<_$PhoneDatabase, $ChatTableTable> {
  $$ChatTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get current => $composableBuilder(
    column: $table.current,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deliveredUpTo => $composableBuilder(
    column: $table.deliveredUpTo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get readUpTo => $composableBuilder(
    column: $table.readUpTo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seenUpTo => $composableBuilder(
    column: $table.seenUpTo,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ChatTableTableOrderingComposer
    extends Composer<_$PhoneDatabase, $ChatTableTable> {
  $$ChatTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get current => $composableBuilder(
    column: $table.current,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deliveredUpTo => $composableBuilder(
    column: $table.deliveredUpTo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get readUpTo => $composableBuilder(
    column: $table.readUpTo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seenUpTo => $composableBuilder(
    column: $table.seenUpTo,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ChatTableTableAnnotationComposer
    extends Composer<_$PhoneDatabase, $ChatTableTable> {
  $$ChatTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get current =>
      $composableBuilder(column: $table.current, builder: (column) => column);

  GeneratedColumn<bool> get hidden =>
      $composableBuilder(column: $table.hidden, builder: (column) => column);

  GeneratedColumn<int> get deliveredUpTo => $composableBuilder(
    column: $table.deliveredUpTo,
    builder: (column) => column,
  );

  GeneratedColumn<int> get readUpTo =>
      $composableBuilder(column: $table.readUpTo, builder: (column) => column);

  GeneratedColumn<int> get seenUpTo =>
      $composableBuilder(column: $table.seenUpTo, builder: (column) => column);
}

class $$ChatTableTableTableManager
    extends
        RootTableManager<
          _$PhoneDatabase,
          $ChatTableTable,
          ChatRow,
          $$ChatTableTableFilterComposer,
          $$ChatTableTableOrderingComposer,
          $$ChatTableTableAnnotationComposer,
          $$ChatTableTableCreateCompanionBuilder,
          $$ChatTableTableUpdateCompanionBuilder,
          (ChatRow, BaseReferences<_$PhoneDatabase, $ChatTableTable, ChatRow>),
          ChatRow,
          PrefetchHooks Function()
        > {
  $$ChatTableTableTableManager(_$PhoneDatabase db, $ChatTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChatTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChatTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChatTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> accountId = const Value.absent(),
                Value<String?> current = const Value.absent(),
                Value<bool> hidden = const Value.absent(),
                Value<int> deliveredUpTo = const Value.absent(),
                Value<int> readUpTo = const Value.absent(),
                Value<int> seenUpTo = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChatTableCompanion(
                id: id,
                accountId: accountId,
                current: current,
                hidden: hidden,
                deliveredUpTo: deliveredUpTo,
                readUpTo: readUpTo,
                seenUpTo: seenUpTo,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> accountId = const Value.absent(),
                Value<String?> current = const Value.absent(),
                required bool hidden,
                required int deliveredUpTo,
                required int readUpTo,
                required int seenUpTo,
                Value<int> rowid = const Value.absent(),
              }) => ChatTableCompanion.insert(
                id: id,
                accountId: accountId,
                current: current,
                hidden: hidden,
                deliveredUpTo: deliveredUpTo,
                readUpTo: readUpTo,
                seenUpTo: seenUpTo,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ChatTableTable, ChatRow>(table),
                  BaseReferences<_$PhoneDatabase, $ChatTableTable, ChatRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ChatTableTableProcessedTableManager =
    ProcessedTableManager<
      _$PhoneDatabase,
      $ChatTableTable,
      ChatRow,
      $$ChatTableTableFilterComposer,
      $$ChatTableTableOrderingComposer,
      $$ChatTableTableAnnotationComposer,
      $$ChatTableTableCreateCompanionBuilder,
      $$ChatTableTableUpdateCompanionBuilder,
      (ChatRow, BaseReferences<_$PhoneDatabase, $ChatTableTable, ChatRow>),
      ChatRow,
      PrefetchHooks Function()
    >;
typedef $$LineTableTableCreateCompanionBuilder = LineTableCompanion Function({
  required String id,
  required String chatId,
  required bool mine,
  required int at,
  Value<String?> eventId,
  Value<int?> seq,
  Value<String?> words,
  Value<String?> noteId,
  Value<double?> seconds,
  required LineState state,
  Value<int> rowid,
});
typedef $$LineTableTableUpdateCompanionBuilder = LineTableCompanion Function({
  Value<String> id,
  Value<String> chatId,
  Value<bool> mine,
  Value<int> at,
  Value<String?> eventId,
  Value<int?> seq,
  Value<String?> words,
  Value<String?> noteId,
  Value<double?> seconds,
  Value<LineState> state,
  Value<int> rowid,
});

class $$LineTableTableFilterComposer
    extends Composer<_$PhoneDatabase, $LineTableTable> {
  $$LineTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chatId => $composableBuilder(
    column: $table.chatId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get mine => $composableBuilder(
    column: $table.mine,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get eventId => $composableBuilder(
    column: $table.eventId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get words => $composableBuilder(
    column: $table.words,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get noteId => $composableBuilder(
    column: $table.noteId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get seconds => $composableBuilder(
    column: $table.seconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<LineState, LineState, String> get state =>
      $composableBuilder(
        column: $table.state,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$LineTableTableOrderingComposer
    extends Composer<_$PhoneDatabase, $LineTableTable> {
  $$LineTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chatId => $composableBuilder(
    column: $table.chatId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get mine => $composableBuilder(
    column: $table.mine,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get eventId => $composableBuilder(
    column: $table.eventId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get words => $composableBuilder(
    column: $table.words,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get noteId => $composableBuilder(
    column: $table.noteId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get seconds => $composableBuilder(
    column: $table.seconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LineTableTableAnnotationComposer
    extends Composer<_$PhoneDatabase, $LineTableTable> {
  $$LineTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get chatId =>
      $composableBuilder(column: $table.chatId, builder: (column) => column);

  GeneratedColumn<bool> get mine =>
      $composableBuilder(column: $table.mine, builder: (column) => column);

  GeneratedColumn<int> get at =>
      $composableBuilder(column: $table.at, builder: (column) => column);

  GeneratedColumn<String> get eventId =>
      $composableBuilder(column: $table.eventId, builder: (column) => column);

  GeneratedColumn<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => column);

  GeneratedColumn<String> get words =>
      $composableBuilder(column: $table.words, builder: (column) => column);

  GeneratedColumn<String> get noteId =>
      $composableBuilder(column: $table.noteId, builder: (column) => column);

  GeneratedColumn<double> get seconds =>
      $composableBuilder(column: $table.seconds, builder: (column) => column);

  GeneratedColumnWithTypeConverter<LineState, String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);
}

class $$LineTableTableTableManager
    extends
        RootTableManager<
          _$PhoneDatabase,
          $LineTableTable,
          LineRow,
          $$LineTableTableFilterComposer,
          $$LineTableTableOrderingComposer,
          $$LineTableTableAnnotationComposer,
          $$LineTableTableCreateCompanionBuilder,
          $$LineTableTableUpdateCompanionBuilder,
          (LineRow, BaseReferences<_$PhoneDatabase, $LineTableTable, LineRow>),
          LineRow,
          PrefetchHooks Function()
        > {
  $$LineTableTableTableManager(_$PhoneDatabase db, $LineTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LineTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LineTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LineTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> chatId = const Value.absent(),
                Value<bool> mine = const Value.absent(),
                Value<int> at = const Value.absent(),
                Value<String?> eventId = const Value.absent(),
                Value<int?> seq = const Value.absent(),
                Value<String?> words = const Value.absent(),
                Value<String?> noteId = const Value.absent(),
                Value<double?> seconds = const Value.absent(),
                Value<LineState> state = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LineTableCompanion(
                id: id,
                chatId: chatId,
                mine: mine,
                at: at,
                eventId: eventId,
                seq: seq,
                words: words,
                noteId: noteId,
                seconds: seconds,
                state: state,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String chatId,
                required bool mine,
                required int at,
                Value<String?> eventId = const Value.absent(),
                Value<int?> seq = const Value.absent(),
                Value<String?> words = const Value.absent(),
                Value<String?> noteId = const Value.absent(),
                Value<double?> seconds = const Value.absent(),
                required LineState state,
                Value<int> rowid = const Value.absent(),
              }) => LineTableCompanion.insert(
                id: id,
                chatId: chatId,
                mine: mine,
                at: at,
                eventId: eventId,
                seq: seq,
                words: words,
                noteId: noteId,
                seconds: seconds,
                state: state,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LineTableTable, LineRow>(table),
                  BaseReferences<_$PhoneDatabase, $LineTableTable, LineRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LineTableTableProcessedTableManager =
    ProcessedTableManager<
      _$PhoneDatabase,
      $LineTableTable,
      LineRow,
      $$LineTableTableFilterComposer,
      $$LineTableTableOrderingComposer,
      $$LineTableTableAnnotationComposer,
      $$LineTableTableCreateCompanionBuilder,
      $$LineTableTableUpdateCompanionBuilder,
      (LineRow, BaseReferences<_$PhoneDatabase, $LineTableTable, LineRow>),
      LineRow,
      PrefetchHooks Function()
    >;
typedef $$FactTableTableCreateCompanionBuilder = FactTableCompanion Function({
  required String eventId,
  required String chatId,
  required String decision,
  Value<int> rowid,
});
typedef $$FactTableTableUpdateCompanionBuilder = FactTableCompanion Function({
  Value<String> eventId,
  Value<String> chatId,
  Value<String> decision,
  Value<int> rowid,
});

class $$FactTableTableFilterComposer
    extends Composer<_$PhoneDatabase, $FactTableTable> {
  $$FactTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get eventId => $composableBuilder(
    column: $table.eventId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chatId => $composableBuilder(
    column: $table.chatId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get decision => $composableBuilder(
    column: $table.decision,
    builder: (column) => ColumnFilters(column),
  );
}

class $$FactTableTableOrderingComposer
    extends Composer<_$PhoneDatabase, $FactTableTable> {
  $$FactTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get eventId => $composableBuilder(
    column: $table.eventId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chatId => $composableBuilder(
    column: $table.chatId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get decision => $composableBuilder(
    column: $table.decision,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$FactTableTableAnnotationComposer
    extends Composer<_$PhoneDatabase, $FactTableTable> {
  $$FactTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get eventId =>
      $composableBuilder(column: $table.eventId, builder: (column) => column);

  GeneratedColumn<String> get chatId =>
      $composableBuilder(column: $table.chatId, builder: (column) => column);

  GeneratedColumn<String> get decision =>
      $composableBuilder(column: $table.decision, builder: (column) => column);
}

class $$FactTableTableTableManager
    extends
        RootTableManager<
          _$PhoneDatabase,
          $FactTableTable,
          FactRow,
          $$FactTableTableFilterComposer,
          $$FactTableTableOrderingComposer,
          $$FactTableTableAnnotationComposer,
          $$FactTableTableCreateCompanionBuilder,
          $$FactTableTableUpdateCompanionBuilder,
          (FactRow, BaseReferences<_$PhoneDatabase, $FactTableTable, FactRow>),
          FactRow,
          PrefetchHooks Function()
        > {
  $$FactTableTableTableManager(_$PhoneDatabase db, $FactTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FactTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FactTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FactTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> eventId = const Value.absent(),
                Value<String> chatId = const Value.absent(),
                Value<String> decision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FactTableCompanion(
                eventId: eventId,
                chatId: chatId,
                decision: decision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String eventId,
                required String chatId,
                required String decision,
                Value<int> rowid = const Value.absent(),
              }) => FactTableCompanion.insert(
                eventId: eventId,
                chatId: chatId,
                decision: decision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FactTableTable, FactRow>(table),
                  BaseReferences<_$PhoneDatabase, $FactTableTable, FactRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$FactTableTableProcessedTableManager =
    ProcessedTableManager<
      _$PhoneDatabase,
      $FactTableTable,
      FactRow,
      $$FactTableTableFilterComposer,
      $$FactTableTableOrderingComposer,
      $$FactTableTableAnnotationComposer,
      $$FactTableTableCreateCompanionBuilder,
      $$FactTableTableUpdateCompanionBuilder,
      (FactRow, BaseReferences<_$PhoneDatabase, $FactTableTable, FactRow>),
      FactRow,
      PrefetchHooks Function()
    >;
typedef $$PersonTableTableCreateCompanionBuilder =
    PersonTableCompanion Function({
      required String accountId,
      required String contact,
      Value<int> rowid,
    });
typedef $$PersonTableTableUpdateCompanionBuilder =
    PersonTableCompanion Function({
      Value<String> accountId,
      Value<String> contact,
      Value<int> rowid,
    });

class $$PersonTableTableFilterComposer
    extends Composer<_$PhoneDatabase, $PersonTableTable> {
  $$PersonTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contact => $composableBuilder(
    column: $table.contact,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PersonTableTableOrderingComposer
    extends Composer<_$PhoneDatabase, $PersonTableTable> {
  $$PersonTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contact => $composableBuilder(
    column: $table.contact,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PersonTableTableAnnotationComposer
    extends Composer<_$PhoneDatabase, $PersonTableTable> {
  $$PersonTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get contact =>
      $composableBuilder(column: $table.contact, builder: (column) => column);
}

class $$PersonTableTableTableManager
    extends
        RootTableManager<
          _$PhoneDatabase,
          $PersonTableTable,
          PersonRow,
          $$PersonTableTableFilterComposer,
          $$PersonTableTableOrderingComposer,
          $$PersonTableTableAnnotationComposer,
          $$PersonTableTableCreateCompanionBuilder,
          $$PersonTableTableUpdateCompanionBuilder,
          (
            PersonRow,
            BaseReferences<_$PhoneDatabase, $PersonTableTable, PersonRow>,
          ),
          PersonRow,
          PrefetchHooks Function()
        > {
  $$PersonTableTableTableManager(_$PhoneDatabase db, $PersonTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PersonTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PersonTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PersonTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> accountId = const Value.absent(),
                Value<String> contact = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PersonTableCompanion(
                accountId: accountId,
                contact: contact,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String accountId,
                required String contact,
                Value<int> rowid = const Value.absent(),
              }) => PersonTableCompanion.insert(
                accountId: accountId,
                contact: contact,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PersonTableTable, PersonRow>(table),
                  BaseReferences<_$PhoneDatabase, $PersonTableTable, PersonRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PersonTableTableProcessedTableManager =
    ProcessedTableManager<
      _$PhoneDatabase,
      $PersonTableTable,
      PersonRow,
      $$PersonTableTableFilterComposer,
      $$PersonTableTableOrderingComposer,
      $$PersonTableTableAnnotationComposer,
      $$PersonTableTableCreateCompanionBuilder,
      $$PersonTableTableUpdateCompanionBuilder,
      (
        PersonRow,
        BaseReferences<_$PhoneDatabase, $PersonTableTable, PersonRow>,
      ),
      PersonRow,
      PrefetchHooks Function()
    >;
typedef $$CallTableTableCreateCompanionBuilder = CallTableCompanion Function({
  required String callId,
  required String item,
  Value<int> rowid,
});
typedef $$CallTableTableUpdateCompanionBuilder = CallTableCompanion Function({
  Value<String> callId,
  Value<String> item,
  Value<int> rowid,
});

class $$CallTableTableFilterComposer
    extends Composer<_$PhoneDatabase, $CallTableTable> {
  $$CallTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get callId => $composableBuilder(
    column: $table.callId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get item => $composableBuilder(
    column: $table.item,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CallTableTableOrderingComposer
    extends Composer<_$PhoneDatabase, $CallTableTable> {
  $$CallTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get callId => $composableBuilder(
    column: $table.callId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get item => $composableBuilder(
    column: $table.item,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CallTableTableAnnotationComposer
    extends Composer<_$PhoneDatabase, $CallTableTable> {
  $$CallTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get callId =>
      $composableBuilder(column: $table.callId, builder: (column) => column);

  GeneratedColumn<String> get item =>
      $composableBuilder(column: $table.item, builder: (column) => column);
}

class $$CallTableTableTableManager
    extends
        RootTableManager<
          _$PhoneDatabase,
          $CallTableTable,
          CallRow,
          $$CallTableTableFilterComposer,
          $$CallTableTableOrderingComposer,
          $$CallTableTableAnnotationComposer,
          $$CallTableTableCreateCompanionBuilder,
          $$CallTableTableUpdateCompanionBuilder,
          (CallRow, BaseReferences<_$PhoneDatabase, $CallTableTable, CallRow>),
          CallRow,
          PrefetchHooks Function()
        > {
  $$CallTableTableTableManager(_$PhoneDatabase db, $CallTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CallTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CallTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CallTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> callId = const Value.absent(),
            Value<String> item = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => CallTableCompanion(callId: callId, item: item, rowid: rowid),
          createCompanionCallback:
              ({
                required String callId,
                required String item,
                Value<int> rowid = const Value.absent(),
              }) => CallTableCompanion.insert(
                callId: callId,
                item: item,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CallTableTable, CallRow>(table),
                  BaseReferences<_$PhoneDatabase, $CallTableTable, CallRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CallTableTableProcessedTableManager =
    ProcessedTableManager<
      _$PhoneDatabase,
      $CallTableTable,
      CallRow,
      $$CallTableTableFilterComposer,
      $$CallTableTableOrderingComposer,
      $$CallTableTableAnnotationComposer,
      $$CallTableTableCreateCompanionBuilder,
      $$CallTableTableUpdateCompanionBuilder,
      (CallRow, BaseReferences<_$PhoneDatabase, $CallTableTable, CallRow>),
      CallRow,
      PrefetchHooks Function()
    >;
typedef $$AlertTableTableCreateCompanionBuilder = AlertTableCompanion Function({
  Value<int> place,
  required String id,
  required String decision,
  required bool seen,
});
typedef $$AlertTableTableUpdateCompanionBuilder = AlertTableCompanion Function({
  Value<int> place,
  Value<String> id,
  Value<String> decision,
  Value<bool> seen,
});

class $$AlertTableTableFilterComposer
    extends Composer<_$PhoneDatabase, $AlertTableTable> {
  $$AlertTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get place => $composableBuilder(
    column: $table.place,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get decision => $composableBuilder(
    column: $table.decision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get seen => $composableBuilder(
    column: $table.seen,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AlertTableTableOrderingComposer
    extends Composer<_$PhoneDatabase, $AlertTableTable> {
  $$AlertTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get place => $composableBuilder(
    column: $table.place,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get decision => $composableBuilder(
    column: $table.decision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get seen => $composableBuilder(
    column: $table.seen,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AlertTableTableAnnotationComposer
    extends Composer<_$PhoneDatabase, $AlertTableTable> {
  $$AlertTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get place =>
      $composableBuilder(column: $table.place, builder: (column) => column);

  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get decision =>
      $composableBuilder(column: $table.decision, builder: (column) => column);

  GeneratedColumn<bool> get seen =>
      $composableBuilder(column: $table.seen, builder: (column) => column);
}

class $$AlertTableTableTableManager
    extends
        RootTableManager<
          _$PhoneDatabase,
          $AlertTableTable,
          AlertRow,
          $$AlertTableTableFilterComposer,
          $$AlertTableTableOrderingComposer,
          $$AlertTableTableAnnotationComposer,
          $$AlertTableTableCreateCompanionBuilder,
          $$AlertTableTableUpdateCompanionBuilder,
          (
            AlertRow,
            BaseReferences<_$PhoneDatabase, $AlertTableTable, AlertRow>,
          ),
          AlertRow,
          PrefetchHooks Function()
        > {
  $$AlertTableTableTableManager(_$PhoneDatabase db, $AlertTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AlertTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AlertTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AlertTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> place = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<String> decision = const Value.absent(),
                Value<bool> seen = const Value.absent(),
              }) => AlertTableCompanion(
                place: place,
                id: id,
                decision: decision,
                seen: seen,
              ),
          createCompanionCallback:
              ({
                Value<int> place = const Value.absent(),
                required String id,
                required String decision,
                required bool seen,
              }) => AlertTableCompanion.insert(
                place: place,
                id: id,
                decision: decision,
                seen: seen,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AlertTableTable, AlertRow>(table),
                  BaseReferences<_$PhoneDatabase, $AlertTableTable, AlertRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AlertTableTableProcessedTableManager =
    ProcessedTableManager<
      _$PhoneDatabase,
      $AlertTableTable,
      AlertRow,
      $$AlertTableTableFilterComposer,
      $$AlertTableTableOrderingComposer,
      $$AlertTableTableAnnotationComposer,
      $$AlertTableTableCreateCompanionBuilder,
      $$AlertTableTableUpdateCompanionBuilder,
      (AlertRow, BaseReferences<_$PhoneDatabase, $AlertTableTable, AlertRow>),
      AlertRow,
      PrefetchHooks Function()
    >;
typedef $$ItemTableTableCreateCompanionBuilder = ItemTableCompanion Function({
  required String id,
  required int at,
  Value<int> rowid,
});
typedef $$ItemTableTableUpdateCompanionBuilder = ItemTableCompanion Function({
  Value<String> id,
  Value<int> at,
  Value<int> rowid,
});

class $$ItemTableTableFilterComposer
    extends Composer<_$PhoneDatabase, $ItemTableTable> {
  $$ItemTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ItemTableTableOrderingComposer
    extends Composer<_$PhoneDatabase, $ItemTableTable> {
  $$ItemTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ItemTableTableAnnotationComposer
    extends Composer<_$PhoneDatabase, $ItemTableTable> {
  $$ItemTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get at =>
      $composableBuilder(column: $table.at, builder: (column) => column);
}

class $$ItemTableTableTableManager
    extends
        RootTableManager<
          _$PhoneDatabase,
          $ItemTableTable,
          ItemRow,
          $$ItemTableTableFilterComposer,
          $$ItemTableTableOrderingComposer,
          $$ItemTableTableAnnotationComposer,
          $$ItemTableTableCreateCompanionBuilder,
          $$ItemTableTableUpdateCompanionBuilder,
          (ItemRow, BaseReferences<_$PhoneDatabase, $ItemTableTable, ItemRow>),
          ItemRow,
          PrefetchHooks Function()
        > {
  $$ItemTableTableTableManager(_$PhoneDatabase db, $ItemTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ItemTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ItemTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ItemTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<int> at = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => ItemTableCompanion(id: id, at: at, rowid: rowid),
          createCompanionCallback: ({
            required String id,
            required int at,
            Value<int> rowid = const Value.absent(),
          }) => ItemTableCompanion.insert(id: id, at: at, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ItemTableTable, ItemRow>(table),
                  BaseReferences<_$PhoneDatabase, $ItemTableTable, ItemRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ItemTableTableProcessedTableManager =
    ProcessedTableManager<
      _$PhoneDatabase,
      $ItemTableTable,
      ItemRow,
      $$ItemTableTableFilterComposer,
      $$ItemTableTableOrderingComposer,
      $$ItemTableTableAnnotationComposer,
      $$ItemTableTableCreateCompanionBuilder,
      $$ItemTableTableUpdateCompanionBuilder,
      (ItemRow, BaseReferences<_$PhoneDatabase, $ItemTableTable, ItemRow>),
      ItemRow,
      PrefetchHooks Function()
    >;
typedef $$SoundTableTableCreateCompanionBuilder = SoundTableCompanion Function({
  required String noteId,
  required Uint8List sound,
  required bool told,
  Value<int> rowid,
});
typedef $$SoundTableTableUpdateCompanionBuilder = SoundTableCompanion Function({
  Value<String> noteId,
  Value<Uint8List> sound,
  Value<bool> told,
  Value<int> rowid,
});

class $$SoundTableTableFilterComposer
    extends Composer<_$PhoneDatabase, $SoundTableTable> {
  $$SoundTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get noteId => $composableBuilder(
    column: $table.noteId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get sound => $composableBuilder(
    column: $table.sound,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get told => $composableBuilder(
    column: $table.told,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SoundTableTableOrderingComposer
    extends Composer<_$PhoneDatabase, $SoundTableTable> {
  $$SoundTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get noteId => $composableBuilder(
    column: $table.noteId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get sound => $composableBuilder(
    column: $table.sound,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get told => $composableBuilder(
    column: $table.told,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SoundTableTableAnnotationComposer
    extends Composer<_$PhoneDatabase, $SoundTableTable> {
  $$SoundTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get noteId =>
      $composableBuilder(column: $table.noteId, builder: (column) => column);

  GeneratedColumn<Uint8List> get sound =>
      $composableBuilder(column: $table.sound, builder: (column) => column);

  GeneratedColumn<bool> get told =>
      $composableBuilder(column: $table.told, builder: (column) => column);
}

class $$SoundTableTableTableManager
    extends
        RootTableManager<
          _$PhoneDatabase,
          $SoundTableTable,
          SoundRow,
          $$SoundTableTableFilterComposer,
          $$SoundTableTableOrderingComposer,
          $$SoundTableTableAnnotationComposer,
          $$SoundTableTableCreateCompanionBuilder,
          $$SoundTableTableUpdateCompanionBuilder,
          (
            SoundRow,
            BaseReferences<_$PhoneDatabase, $SoundTableTable, SoundRow>,
          ),
          SoundRow,
          PrefetchHooks Function()
        > {
  $$SoundTableTableTableManager(_$PhoneDatabase db, $SoundTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SoundTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SoundTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SoundTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> noteId = const Value.absent(),
                Value<Uint8List> sound = const Value.absent(),
                Value<bool> told = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SoundTableCompanion(
                noteId: noteId,
                sound: sound,
                told: told,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String noteId,
                required Uint8List sound,
                required bool told,
                Value<int> rowid = const Value.absent(),
              }) => SoundTableCompanion.insert(
                noteId: noteId,
                sound: sound,
                told: told,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SoundTableTable, SoundRow>(table),
                  BaseReferences<_$PhoneDatabase, $SoundTableTable, SoundRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SoundTableTableProcessedTableManager =
    ProcessedTableManager<
      _$PhoneDatabase,
      $SoundTableTable,
      SoundRow,
      $$SoundTableTableFilterComposer,
      $$SoundTableTableOrderingComposer,
      $$SoundTableTableAnnotationComposer,
      $$SoundTableTableCreateCompanionBuilder,
      $$SoundTableTableUpdateCompanionBuilder,
      (SoundRow, BaseReferences<_$PhoneDatabase, $SoundTableTable, SoundRow>),
      SoundRow,
      PrefetchHooks Function()
    >;
typedef $$OneTableTableCreateCompanionBuilder = OneTableCompanion Function({
  required String name,
  required String value,
  Value<int> rowid,
});
typedef $$OneTableTableUpdateCompanionBuilder = OneTableCompanion Function({
  Value<String> name,
  Value<String> value,
  Value<int> rowid,
});

class $$OneTableTableFilterComposer
    extends Composer<_$PhoneDatabase, $OneTableTable> {
  $$OneTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OneTableTableOrderingComposer
    extends Composer<_$PhoneDatabase, $OneTableTable> {
  $$OneTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OneTableTableAnnotationComposer
    extends Composer<_$PhoneDatabase, $OneTableTable> {
  $$OneTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$OneTableTableTableManager
    extends
        RootTableManager<
          _$PhoneDatabase,
          $OneTableTable,
          OneRow,
          $$OneTableTableFilterComposer,
          $$OneTableTableOrderingComposer,
          $$OneTableTableAnnotationComposer,
          $$OneTableTableCreateCompanionBuilder,
          $$OneTableTableUpdateCompanionBuilder,
          (OneRow, BaseReferences<_$PhoneDatabase, $OneTableTable, OneRow>),
          OneRow,
          PrefetchHooks Function()
        > {
  $$OneTableTableTableManager(_$PhoneDatabase db, $OneTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OneTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OneTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OneTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> name = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => OneTableCompanion(name: name, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String name,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => OneTableCompanion.insert(
                name: name,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OneTableTable, OneRow>(table),
                  BaseReferences<_$PhoneDatabase, $OneTableTable, OneRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OneTableTableProcessedTableManager =
    ProcessedTableManager<
      _$PhoneDatabase,
      $OneTableTable,
      OneRow,
      $$OneTableTableFilterComposer,
      $$OneTableTableOrderingComposer,
      $$OneTableTableAnnotationComposer,
      $$OneTableTableCreateCompanionBuilder,
      $$OneTableTableUpdateCompanionBuilder,
      (OneRow, BaseReferences<_$PhoneDatabase, $OneTableTable, OneRow>),
      OneRow,
      PrefetchHooks Function()
    >;

class $PhoneDatabaseManager {
  final _$PhoneDatabase _db;
  $PhoneDatabaseManager(this._db);
  $$ChatTableTableTableManager get chatTable =>
      $$ChatTableTableTableManager(_db, _db.chatTable);
  $$LineTableTableTableManager get lineTable =>
      $$LineTableTableTableManager(_db, _db.lineTable);
  $$FactTableTableTableManager get factTable =>
      $$FactTableTableTableManager(_db, _db.factTable);
  $$PersonTableTableTableManager get personTable =>
      $$PersonTableTableTableManager(_db, _db.personTable);
  $$CallTableTableTableManager get callTable =>
      $$CallTableTableTableManager(_db, _db.callTable);
  $$AlertTableTableTableManager get alertTable =>
      $$AlertTableTableTableManager(_db, _db.alertTable);
  $$ItemTableTableTableManager get itemTable =>
      $$ItemTableTableTableManager(_db, _db.itemTable);
  $$SoundTableTableTableManager get soundTable =>
      $$SoundTableTableTableManager(_db, _db.soundTable);
  $$OneTableTableTableManager get oneTable =>
      $$OneTableTableTableManager(_db, _db.oneTable);
}
