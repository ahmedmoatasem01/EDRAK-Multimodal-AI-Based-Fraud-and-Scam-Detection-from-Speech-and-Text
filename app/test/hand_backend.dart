import 'dart:async';

import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:flutter/foundation.dart';

/// A back end that does only what the test says.
class HandBackend implements Backend {
  final _messages = StreamController<ServerMessage>.broadcast(sync: true);
  final sent = <PhoneMessage>[];
  void Function(PhoneMessage message)? onSend;

  @override
  final ValueNotifier<bool> online = ValueNotifier(true);

  @override
  Stream<ServerMessage> get messages => _messages.stream;

  void say(ServerMessage message) => _messages.add(message);

  int starts = 0;

  @override
  void start() => starts++;

  @override
  Future<void> close() => _messages.close();

  @override
  bool send(PhoneMessage message) {
    if (online.value) {
      sent.add(message);
      onSend?.call(message);
    }
    return online.value;
  }

  /// The calls that the phone told of.
  final expected = <String>[];

  @override
  void expectCall(String callId) => expected.add(callId);

  final reports = <Report>[];

  @override
  Future<void> report(Report report) async => reports.add(report);

  /// The newest decision of a chat, as the server knows it.
  final newest = <String, Decision>{};

  @override
  Future<Decision?> protection(String conversationId) async =>
      newest[conversationId];

  /// What was asked about voice notes, and the sounds that the server has.
  final aboutNotes = <String>[];
  final sounds = <String, Uint8List>{};

  /// The live connection is there, but these requests do not get through.
  bool notesBreak = false;

  void _note(String what) {
    if (notesBreak || !online.value) throw const OfflineException();
    aboutNotes.add(what);
  }

  @override
  Future<SentNote> sendNote(NewNote note, Uint8List audio) async {
    _note('send ${note.clientId}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    sounds['n-${note.clientId}'] = audio;
    return SentNote(
      eventId: 'e-${note.clientId}',
      seq: 100,
      noteId: 'n-${note.clientId}',
    );
  }

  @override
  Future<Uint8List> noteAudio(String noteId) async {
    _note('audio $noteId');
    return sounds[noteId] ?? (throw const BackendException('not_found'));
  }

  @override
  Future<void> noteReceived(String noteId) async => _note('received $noteId');

  /// The people of this account, as the server knows them. Null: no answer.
  List<Contact>? people;

  @override
  Future<List<Contact>> contacts() async =>
      people ?? (throw const OfflineException());

  /// The other requests get no answer.
  @override
  dynamic noSuchMethod(Invocation invocation) => throw const OfflineException();
}

const _ui = DecisionUi(
  sound: false,
  vibrate: false,
  fullScreen: false,
  protectionNotice: false,
  badges: [],
  showToOtherParty: false,
);
DecisionUi _loud({required bool fullScreen}) => DecisionUi(
  sound: true,
  vibrate: true,
  fullScreen: fullScreen,
  protectionNotice: false,
  badges: [],
  showToOtherParty: false,
);

DecisionItem decision(
  int seq,
  Level level, {
  String event = 'e1',
  String object = 'OTP',
  bool? checked = true,
  bool loud = false,
  bool fullScreen = false,
  String chat = 'c',
  DateTime? at,
}) => DecisionItem(
  itemId: 'd$seq',
  decision: Decision(
    conversationId: chat,
    eventId: event,
    cardId: 'card-$event',
    revision: 0,
    decisionSeq: seq,
    decidedAt: at ?? DateTime.utc(2026),
    level: level,
    reason: level == Level.safe
        ? null
        : Reason(template: 'warn:request', facts: {'object_type': object}),
    help: null,
    ui: loud ? _loud(fullScreen: fullScreen) : _ui,
    slots: [
      Slot(
        slotId: object,
        action: null,
        objectType: null,
        status: 'pending',
        level: level,
      ),
    ],
    text: '',
    checked: checked,
  ),
);

MessageItem message(int seq, {String? event, VoiceNote? note}) => MessageItem(
  itemId: 'm$seq',
  eventId: event ?? 'e$seq',
  conversationId: 'c',
  seq: seq,
  from: 'them',
  channel: note == null ? MessageChannel.chat : MessageChannel.voiceNote,
  sentAt: DateTime.utc(2026, 1, 1, 0, seq),
  text: note == null ? 'hello $seq' : null,
  note: note,
);
