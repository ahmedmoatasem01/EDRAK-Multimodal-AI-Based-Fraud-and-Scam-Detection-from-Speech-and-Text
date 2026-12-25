import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:edrak/data/fake/golden_conversations.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/parts.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';

/// Something the protected person does in the script. The server cannot do it, so the phone is asked to.
class Say {
  const Say(this.conversationId, this.text);

  final String conversationId;
  final String text;
}

/// A server inside the app that plays one [Script]. It keeps the rules of Appendix C: items wait for their `ack`,
/// decisions count up, a repeated `client_id` creates nothing new. It never decides anything itself: every level and
/// reason is what the rules decided for the golden set.
class FakeBackend implements Backend {
  FakeBackend(this.script, {this.now = DateTime.now});

  final Script script;
  final DateTime Function() now;

  static const _ringingTime = Duration(seconds: 45);
  static const _typingTime = Duration(milliseconds: 1200);
  static const _uuid = Uuid();

  final _messages = StreamController<ServerMessage>.broadcast();
  final _says = StreamController<Say>.broadcast();
  final _online = ValueNotifier(false);
  final _finished = ValueNotifier(false);
  final _timers = <Timer>{};
  final _waiting = <String, ServerItem>{};
  final _accepted = <String, Accepted>{};
  final _startedCalls = <String, _Call>{};
  final _notes = <String, double>{};
  final _sentNotes = <String, SentNote>{};
  final _chats = <String, _Chat>{};
  late Parts _parts = script.parts;
  Profile _profile = const Profile(
    accountId: myAccountId,
    displayName: 'Nour Hassan',
    verifiedBusiness: false,
    status: AccountStatus.active,
    consentVersion: '1',
  );
  _Call? _call;
  (Say, String, Completer<int>)? _expected;
  bool _started = false;

  /// The connection broke. Before `start` requests work, because signing in comes first.
  bool _broken = false;
  bool _closed = false;

  /// What the person of the script wants to say now.
  Stream<Say> get says => _says.stream;

  /// The script has come to its end. The back end goes on answering.
  ValueListenable<bool> get finished => _finished;

  // --- The live connection ---

  @override
  ValueListenable<bool> get online => _online;

  @override
  Stream<ServerMessage> get messages => _messages.stream;

  @override
  void start() {
    if (_started) return;
    _started = true;
    unawaited(_play());
  }

  @override
  Future<void> close() async {
    _closed = true;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    await _messages.close();
    await _says.close();
  }

  @override
  bool send(PhoneMessage message) {
    if (!_online.value) return false;
    switch (message) {
      case SendMessage():
        _after(script.answer, () => _receive(message));
      case Ack(:final itemIds):
        itemIds.forEach(_waiting.remove);
      case SendFeedback():
        _after(script.answer, () => _feedback(message));
      case Ping():
        _emit(const Pong());
      case Hello() || Read() || SendTyping():
        break;
    }
    return true;
  }

  void _emit(ServerMessage message) {
    if (_closed) return;
    if (message is ServerItem) _waiting[message.itemId] = message;
    if (_online.value) _messages.add(message);
  }

  void _connect() {
    _broken = false;
    _online.value = true;
    _emit(Ready(accountId: myAccountId, serverTime: now().toUtc()));
    [..._waiting.values].forEach(_messages.add);
    _chats.values.where((chat) => chat.open).forEach(_sendStatus);
  }

  /// A timer that ends with the back end.
  void _after(Duration time, void Function() then) {
    if (_closed) return;
    late final Timer timer;
    timer = Timer(time, () {
      _timers.remove(timer);
      then();
    });
    _timers.add(timer);
  }

  Future<void> _pause(Duration time) {
    final done = Completer<void>();
    _after(time, done.complete);
    return done.future;
  }

  // --- The script ---

  Future<void> _play() async {
    final played = [
      for (final name in script.conversations) GoldenConversation(name),
    ];
    for (final name in script.history) {
      _addHistory(GoldenConversation(name));
    }
    for (final golden in played) {
      _chats[golden.id] = _Chat(golden.id, golden.person);
    }
    await _pause(script.answer);
    _connect();
    for (final (index, golden) in played.indexed) {
      await _playConversation(golden, first: index == 0);
    }
    _finished.value = true;
  }

  void _addHistory(GoldenConversation golden) {
    final chat = _chats[golden.id] = _Chat(golden.id, golden.person);
    final last = golden.steps.last.atSeconds;
    for (final step in golden.steps) {
      final ago = Duration(seconds: 86400 + (last - step.atSeconds).round());
      final at = now().toUtc().subtract(ago);
      _deliver(chat, step, at: at);
      _decide(chat, step, at: at);
    }
  }

  Future<void> _playConversation(
    GoldenConversation golden, {
    required bool first,
  }) async {
    final chat = _chats[golden.id]!;
    _Call? call;
    var before = 0.0;
    for (final (index, step) in golden.steps.indexed) {
      final gap = step.atSeconds - before;
      before = step.atSeconds;
      final inCall = call != null && !call.over;
      if (step.channel.startsWith('call') &&
          step.channel != 'call_started' &&
          !inCall) {
        continue; // the call ended earlier than in the script
      }
      // A call runs at its real speed. In a chat nobody wants to wait two hours.
      await _pause(_seconds(inCall ? gap : gap.clamp(1.5, 4)));
      final checksOff = first && index == script.chatsOffAt;
      if (checksOff) _setChats(PartState.off);

      switch (step.channel) {
        case 'call_started':
          call = _Call(_uuid.v4(), chat, incoming: true);
          _ring(call);
          if (!await call.connected.future) continue;
          if (!call.checked) continue;
        case 'call_segment' || 'call_audio':
          if (!call!.checked) continue;
        case 'call_ended':
          _end(call!, EndReason.hungUp);
          if (!call.checkedOnce) continue;
        case _ when step.late:
          break;
        case _ when step.mine:
          if (chat.blocked) continue;
          final seq = await _askToSay(chat, step);
          _otherReads(chat, seq);
        default:
          if (chat.blocked) continue;
          if (step.channel == 'chat') {
            _emit(Typing(conversationId: chat.id, on: true));
            await _pause(_typingTime);
            _emit(Typing(conversationId: chat.id, on: false));
          }
          _deliver(chat, step);
      }

      if (checksOff) {
        await _pause(const Duration(seconds: 12));
        _setChats(PartState.on);
      }
      await _pause(script.decision);
      if (!chat.blocked || step.channel.startsWith('call')) {
        _decide(chat, step, inCall: call);
      }
      final offlineFor = first ? script.breaks[index] : null;
      if (offlineFor != null) breakFor(offlineFor);
    }
  }

  static Duration _seconds(num seconds) =>
      Duration(milliseconds: (seconds * 1000).round());

  /// The connection breaks now. The scripts and the tests use it.
  void breakFor(Duration time) {
    _broken = true;
    _online.value = false;
    _after(time, _connect);
  }

  /// Tests raise it. The app asks for it with every new connection.
  String minAppVersion = '0.1.0';

  /// The server ends the session of this phone.
  void endSession(SignedOutWhy why) => _emit(SignedOut(why: why));

  void _setChats(PartState state) {
    _parts = Parts(
      chats: state,
      links: _parts.links,
      voiceNotes: _parts.voiceNotes,
      calls: _parts.calls,
    );
    _emit(PartsChanged(parts: _parts));
  }

  Future<int> _askToSay(_Chat chat, GoldenStep step) {
    final say = Say(chat.id, step.text!);
    final sent = Completer<int>();
    _expected = (say, step.eventId, sent);
    _says.add(say);
    return sent.future;
  }

  // --- Messages and decisions ---

  void _deliver(_Chat chat, GoldenStep step, {DateTime? at}) {
    chat.open = true;
    final note = step.note == null ? null : VoiceNote.fromJson(step.note!);
    if (note != null) _notes[note.noteId] = note.durationS;
    _emit(
      MessageItem(
        itemId: _uuid.v4(),
        eventId: step.eventId,
        conversationId: chat.id,
        seq: ++chat.seq,
        from: chat.person.accountId,
        channel: note == null ? MessageChannel.chat : MessageChannel.voiceNote,
        sentAt: at ?? now().toUtc(),
        text: step.text,
        note: note,
      ),
    );
  }

  void _receive(SendMessage message) {
    final known = _accepted[message.clientId];
    if (known != null) return _emit(known);
    final chat = _chats[message.conversationId];
    final refusal = switch (message.text) {
      _ when chat == null => RejectCode.notYourChat,
      '' => RejectCode.badRequest,
      final text when text.length > SendMessage.maxLength => RejectCode.tooLong,
      _ => null,
    };
    if (refusal != null) {
      return _emit(Rejected(clientId: message.clientId, code: refusal));
    }
    final scripted = switch (_expected) {
      (final say, final eventId, final sent)
          when say.conversationId == chat!.id && say.text == message.text =>
        (eventId, sent),
      _ => null,
    };
    chat!.open = true;
    final eventId = scripted?.$1 ?? _uuid.v4();
    final accepted = Accepted(
      clientId: message.clientId,
      eventId: eventId,
      seq: ++chat.seq,
      at: now().toUtc(),
    );
    _accepted[message.clientId] = accepted;
    _emit(accepted);
    if (scripted != null) {
      _expected = null;
      return scripted.$2.complete(accepted.seq);
    }
    _otherReads(chat, accepted.seq);
    _after(script.decision, () => _repeat(chat, eventId));
  }

  void _otherReads(_Chat chat, int seq) {
    _after(const Duration(milliseconds: 500), () {
      if (seq > chat.delivered) chat.delivered = seq;
      _sendStatus(chat);
    });
    _after(const Duration(milliseconds: 1400), () {
      if (seq > chat.read) chat.read = seq;
      _sendStatus(chat);
    });
  }

  void _sendStatus(_Chat chat) => _emit(
    ChatStatus(
      conversationId: chat.id,
      deliveredUpTo: chat.delivered,
      readUpTo: chat.read,
    ),
  );

  void _decide(_Chat chat, GoldenStep step, {DateTime? at, _Call? inCall}) {
    final golden = step.decision;
    chat.done = step.done;
    // What followed from "I already did it" stays, unless the script now says something stronger.
    final said = chat.afterFeedback;
    final stronger =
        said != null && _rank(said['level']) >= _rank(golden['level']);
    final sent = _send(chat, {
      ...golden,
      if (stronger) ...{...said, 'ui': _silent(golden['ui'])},
      'event_id': step.eventId,
      if (step.note != null) ...{'note_id': step.note!['note_id'], 'part': 1},
    }, at: at);
    if (inCall != null &&
        !inCall.over &&
        sent.level.index >= Level.warn.index) {
      inCall.warned = true;
    }
  }

  static int _rank(Object? level) =>
      const ['SAFE', 'CAUTION', 'WARN', 'HELP_NOW'].indexOf(level! as String);

  static Map<String, dynamic> _silent(Object? ui) => {
    ...ui! as Map<String, dynamic>,
    'sound': false,
    'vibrate': false,
    'full_screen': false,
  };

  Decision _send(_Chat chat, Map<String, dynamic> body, {DateTime? at}) {
    chat.last = {
      ...body,
      'conversation_id': chat.id,
      'decision_seq': ++chat.decisions,
      'decided_at': const Seconds().toJson(at ?? now().toUtc()),
    };
    final decision = Decision.fromJson(chat.last!);
    chat.cards[decision.cardId] = decision;
    _emit(DecisionItem(itemId: _uuid.v4(), decision: decision));
    return decision;
  }

  /// A message that is not in the script changes nothing: its decision repeats what holds for the chat.
  void _repeat(_Chat chat, String eventId, {String? noteId}) {
    if (noteId == null && _parts.chats == PartState.off) return;
    final last = chat.last;
    _send(chat, {
      if (last == null) ...{
        'level': 'SAFE',
        'reason': null,
        'help': null,
        'slots': const <Object>[],
        'text': '',
        'ui': const {
          'sound': false,
          'vibrate': false,
          'full_screen': false,
          'protection_notice': false,
          'badges': <String>[],
          'show_to_other_party': false,
        },
      } else ...{
        for (final key in ['level', 'reason', 'help', 'slots', 'text'])
          key: last[key],
        'ui': _silent(last['ui']),
      },
      'card_id': 'own-$eventId',
      'revision': 0,
      'event_id': eventId,
      if (noteId != null) ...{'note_id': noteId, 'part': 1},
      'checked': true,
      'links': const <Object>[],
      'marks': const <Object>[],
    });
  }

  void _feedback(SendFeedback feedback) {
    _emit(FeedbackSaved(clientId: feedback.clientId));
    if (feedback.kind != FeedbackKind.alreadyDidIt) return;
    for (final chat in _chats.values) {
      final card = chat.cards[feedback.cardId];
      if (card == null || chat.done.isEmpty) continue;
      final what =
          (chat.done[feedback.slotId] ?? chat.done.values.last)
              as Map<String, dynamic>;
      chat.afterFeedback = what;
      _send(chat, {
        ...what,
        'ui': _silent(what['ui']),
        'card_id': card.cardId,
        'revision': card.revision + 1,
        'event_id': card.eventId,
      });
    }
  }

  // --- Requests ---

  Future<T> _answer<T>(T Function() answer) async {
    await _pause(script.answer);
    if (_broken) throw const OfflineException();
    return answer();
  }

  @override
  Future<void> startEmail(String email) => _answer(() {});

  /// Any code works, except 000000 (wrong) and 111111 (too old). An address that starts with `new` needs an invite, and
  /// the invite `wrong` is wrong.
  @override
  Future<bool> verifyEmail({
    required String email,
    required String code,
    String? invite,
  }) => _answer(() {
    if (code == '000000') throw const BackendException('code_wrong');
    if (code == '111111') throw const BackendException('code_expired');
    if (!email.startsWith('new')) return false;
    if (invite == null) throw const BackendException('invite_needed');
    if (invite == 'wrong') throw const BackendException('invite_wrong');
    return _joins();
  });

  /// A new account has no name and has agreed to nothing.
  bool _joins() {
    _profile = const Profile(
      accountId: myAccountId,
      displayName: '',
      verifiedBusiness: false,
      status: AccountStatus.active,
      consentVersion: null,
    );
    return true;
  }

  @override
  Future<bool> signInWithGoogle({required String idToken, String? invite}) =>
      _answer(() {
        if (!idToken.startsWith('new')) return false;
        if (invite == null) throw const BackendException('invite_needed');
        if (invite == 'wrong') throw const BackendException('invite_wrong');
        return _joins();
      });

  @override
  Future<void> signOut() => _answer(() {});

  @override
  Future<Profile> profile() => _answer(() => _profile);

  Profile _change({String? name, String? consent}) => _profile = Profile(
    accountId: _profile.accountId,
    displayName: name ?? _profile.displayName,
    verifiedBusiness: _profile.verifiedBusiness,
    status: _profile.status,
    consentVersion: consent ?? _profile.consentVersion,
  );

  @override
  Future<Profile> changeName(String displayName) =>
      _answer(() => _change(name: displayName));

  @override
  Future<Profile> consent(String version) =>
      _answer(() => _change(consent: version));

  @override
  Future<void> savePushAddress(PushAddress address) => _answer(() {});

  @override
  Future<void> deleteAccount() =>
      _answer(() => _emit(const SignedOut(why: SignedOutWhy.deleted)));

  @override
  Future<List<Contact>> contacts() => _answer(
    () => [
      for (final chat in _chats.values)
        if (chat.open || chat.savedName != null || chat.blocked) chat.contact,
    ],
  );

  /// Two people can be found: mona@mail.example, and hr@mail.example, who is not saved.
  @override
  Future<Person> findPerson(String email) => _answer(() {
    final name = switch (email.trim().toLowerCase()) {
      'mona@mail.example' => 'G04',
      'hr@mail.example' => 'G15',
      _ => throw const BackendException('not_found'),
    };
    final golden = GoldenConversation(name);
    final chat = _chats[golden.id] ??= _Chat(golden.id, golden.person)
      ..savedName = null;
    return Person(
      accountId: chat.person.accountId,
      displayName: chat.person.displayName,
      verifiedBusiness: chat.person.verifiedBusiness,
    );
  });

  _Chat _with(String accountId) => _chats.values.firstWhere(
    (chat) => chat.person.accountId == accountId,
    orElse: () => throw const BackendException('not_found'),
  );

  @override
  Future<Contact> saveContact(NewContact contact) =>
      renameContact(contact.accountId, contact.savedName);

  @override
  Future<Contact> renameContact(String accountId, String savedName) =>
      _answer(() => (_with(accountId)..savedName = savedName).contact);

  @override
  Future<Contact> removeContact(String accountId) =>
      _answer(() => (_with(accountId)..savedName = null).contact);

  @override
  Future<void> block(String accountId, [Block fromWarning = const Block()]) =>
      _answer(() {
        final chat = _with(accountId)..blocked = true;
        _waiting.removeWhere(
          (_, item) => item is MessageItem && item.conversationId == chat.id,
        );
        // The person of the script does not write to somebody blocked, so the script goes on without the line.
        if (_expected case (final say, _, final sent)
            when say.conversationId == chat.id) {
          _expected = null;
          sent.complete(chat.seq);
        }
      });

  @override
  Future<void> unblock(String accountId) =>
      _answer(() => _with(accountId).blocked = false);

  @override
  Future<List<Conversation>> conversations() => _answer(
    () => [
      for (final chat in _chats.values)
        if (chat.open) chat.conversation,
    ],
  );

  @override
  Future<Conversation> openConversation(String accountId) =>
      _answer(() => (_with(accountId)..open = true).conversation);

  @override
  Future<Decision?> protection(String conversationId) => _answer(() {
    final last = _chats[conversationId]?.last;
    return last == null ? null : Decision.fromJson(last);
  });

  @override
  Future<SentNote> sendNote(NewNote note, Uint8List audio) => _answer(() {
    if (_sentNotes[note.clientId] case final sent?) return sent;
    final chat = _chats[note.conversationId];
    if (chat == null) throw const BackendException('not_your_chat');
    chat.open = true;
    final sent = SentNote(
      eventId: _uuid.v4(),
      seq: ++chat.seq,
      noteId: _uuid.v4(),
    );
    _notes[sent.noteId] = note.durationS;
    _otherReads(chat, sent.seq);
    if (_parts.voiceNotes != PartState.off) {
      _after(
        script.decision,
        () => _repeat(chat, sent.eventId, noteId: sent.noteId),
      );
    }
    return _sentNotes[note.clientId] = sent;
  });

  /// Silence of the right length.
  @override
  Future<Uint8List> noteAudio(String noteId) => _answer(() {
    final seconds = _notes[noteId];
    if (seconds == null) throw const BackendException('not_found');
    return _silence(seconds);
  });

  @override
  Future<void> noteReceived(String noteId) => _answer(() {});

  @override
  Future<void> report(Report report) => _answer(() {});

  @override
  Future<void> sandboxAction(SandboxAction action) => _answer(() {});

  @override
  Future<ServerConfig> config() => _answer(
    () =>
        ServerConfig(minAppVersion: minAppVersion, protocol: 1, parts: _parts),
  );

  // --- Calls (rule R2) ---

  _Call _running(String callId, List<CallState> states) {
    final call = _call;
    if (call == null || call.id != callId || !states.contains(call.state)) {
      throw const BackendException('not_now');
    }
    return call;
  }

  CallState _move(_Call call, CallState state, [EndReason? why]) {
    call.state = state;
    _emit(
      CallUpdate(
        callId: call.id,
        conversationId: call.chat.id,
        state: state,
        checked: state == CallState.connected && call.checked,
        endReason: why,
      ),
    );
    return state;
  }

  void _ring(_Call call) {
    _call = _startedCalls[call.id] = call;
    call.chat.open = true;
    _move(call, CallState.ringing);
    _after(_ringingTime, () {
      if (call.state == CallState.ringing) _end(call, EndReason.missed);
    });
  }

  /// The other person accepted the notice already; the audio starts when this phone has joined too.
  void _begin(_Call call) {
    if (call.state != CallState.connecting) return;
    call
      ..checked = _parts.calls != PartState.off
      ..checkedOnce = _parts.calls != PartState.off
      ..connectedAt = now();
    _move(call, CallState.connected);
    call.connected.complete(true);
  }

  CallState _end(_Call call, EndReason why) {
    if (call.over) return CallState.ended;
    final from = call.connectedAt;
    call
      ..checked = false
      ..endReason = why;
    _move(call, CallState.ended, why);
    if (!call.connected.isCompleted) call.connected.complete(false);
    _emit(
      CallItem(
        itemId: _uuid.v4(),
        callId: call.id,
        conversationId: call.chat.id,
        from: call.incoming ? call.chat.person.accountId : myAccountId,
        startedAt: (from ?? now()).toUtc(),
        durationS: from == null
            ? 0
            : now().difference(from).inSeconds.toDouble(),
        endReason: why,
        warned: call.warned,
      ),
    );
    return CallState.ended;
  }

  /// The other person picks up after three seconds.
  @override
  void expectCall(String callId) {}

  @override
  Future<StartedCall> startCall(NewCall call) => _answer(() {
    final chat = _chats[call.conversationId];
    if (chat == null) throw const BackendException('not_your_chat');
    for (final known in _startedCalls.values) {
      if (known.clientId == call.clientId) {
        return StartedCall(callId: known.id, state: known.state);
      }
    }
    final mine = _Call(
      _uuid.v4(),
      chat,
      incoming: false,
      clientId: call.clientId,
    );
    if (_call?.over == false) {
      _startedCalls[mine.id] = mine;
      _end(mine, EndReason.busy);
      return StartedCall(callId: mine.id, state: mine.state);
    }
    _ring(mine);
    _after(const Duration(seconds: 3), () {
      if (mine.state != CallState.ringing) return;
      _move(mine, CallState.answered);
      _after(const Duration(seconds: 1), () {
        if (!mine.over) _move(mine, CallState.connecting);
      });
    });
    return StartedCall(callId: mine.id, state: mine.state);
  });

  @override
  Future<CallState> answerCall(String callId) => _answer(
    () => _move(_running(callId, [CallState.ringing]), CallState.answered),
  );

  @override
  Future<CallState> declineCall(String callId) => _answer(
    () => _end(_running(callId, [CallState.ringing]), EndReason.declined),
  );

  @override
  Future<CallState> cancelCall(String callId) => _answer(
    () => _end(_running(callId, [CallState.ringing]), EndReason.cancelled),
  );

  @override
  Future<CallState> endCall(String callId) =>
      _answer(() => _end(_running(callId, CallState.values), EndReason.hungUp));

  @override
  Future<CallState> acceptNotice(String callId, {required bool accept}) =>
      _answer(() {
        final call = _running(callId, [CallState.answered]);
        return accept
            ? _move(call, CallState.connecting)
            : _end(call, EndReason.noticeDeclined);
      });

  @override
  Future<CallAccess> joinCall(String callId) => _answer(() {
    final call = _running(callId, [CallState.connecting, CallState.connected]);
    _after(const Duration(milliseconds: 800), () => _begin(call));
    return const CallAccess(
      livekitUrl: 'wss://fake.example',
      livekitToken: 'fake',
    );
  });

  @override
  Future<CallInfo> callInfo(String callId) => _answer(() {
    final call = _startedCalls[callId];
    if (call == null) throw const BackendException('not_found');
    return CallInfo(
      state: call.state,
      endReason: call.endReason,
      otherAccountId: call.chat.person.accountId,
    );
  });

  /// A WAV file with 8,000 quiet samples a second.
  static Uint8List _silence(double seconds) {
    final samples = (seconds * 8000).round();
    final bytes = Uint8List(44 + samples)..fillRange(44, 44 + samples, 128);
    final head = ByteData.sublistView(bytes);
    void word(int at, String letters) => bytes.setAll(at, letters.codeUnits);
    word(0, 'RIFF');
    head.setUint32(4, 36 + samples, Endian.little);
    word(8, 'WAVEfmt ');
    head
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, 8000, Endian.little)
      ..setUint32(28, 8000, Endian.little)
      ..setUint16(32, 1, Endian.little)
      ..setUint16(34, 8, Endian.little);
    word(36, 'data');
    head.setUint32(40, samples, Endian.little);
    return bytes;
  }
}

class _Chat {
  _Chat(this.id, this.person) : savedName = person.savedName;

  final String id;
  final Contact person;
  String? savedName;
  bool blocked = false;

  /// It has a message or was opened. Before that the phone does not know it.
  bool open = false;
  int seq = 0;
  int delivered = 0;
  int read = 0;
  int decisions = 0;
  Map<String, dynamic>? last;
  Map<String, dynamic>? afterFeedback;
  Map<String, dynamic> done = const {};
  final cards = <String, Decision>{};

  Contact get contact => Contact(
    accountId: person.accountId,
    displayName: person.displayName,
    savedName: savedName,
    verifiedBusiness: person.verifiedBusiness,
    officialDomains: person.officialDomains,
    blocked: blocked,
    conversationId: open ? id : null,
  );

  Conversation get conversation => Conversation(
    conversationId: id,
    accountId: person.accountId,
    deliveredUpTo: delivered,
    readUpTo: read,
  );
}

class _Call {
  _Call(this.id, this.chat, {required this.incoming, this.clientId});

  final String id;
  final _Chat chat;
  final bool incoming;
  final String? clientId;
  final connected = Completer<bool>();
  CallState state = CallState.ringing;
  EndReason? endReason;
  DateTime? connectedAt;
  bool checked = false;
  bool checkedOnce = false;
  bool warned = false;

  bool get over => state == CallState.ended;
}
