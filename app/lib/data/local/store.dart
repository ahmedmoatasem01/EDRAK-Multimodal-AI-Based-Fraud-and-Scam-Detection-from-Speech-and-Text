import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/current_call.dart';
import 'package:edrak/data/local/keeper.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/features/protection/warning_texts.dart';
import 'package:edrak/platform/call_audio.dart';
import 'package:edrak/platform/note_microphone.dart';
import 'package:edrak/platform/pushes.dart';
import 'package:edrak/platform/warning_signal.dart';
import 'package:edrak/texts.dart';

/// Whether an account is on this phone. After signing out the store is empty and does not connect, also while the last
/// page still moves away. Every sign-in switches it on.
final accountHereProvider = NotifierProvider<AccountHere, bool>(
  AccountHere.new,
);

class AccountHere extends Notifier<bool> {
  @override
  bool build() => true;

  void change({required bool here}) => state = here;
}

final storeProvider = NotifierProvider<Store, StoreData>(Store.new);

/// Keeps what the back end sends, and sends what the person writes. All screens read from here.
///
/// The rules of Appendix C are here once, for the fake and for the real back end: an item is kept before its `ack`, a
/// repeated item changes nothing, the highest `decision_seq` wins, unsent messages go out again after a break.
///
/// It works in the memory. With the real back end a [Keeper] writes every change into the encrypted database.
class Store extends Notifier<StoreData> {
  /// Without a decision for this long, a message says "Not checked" (rule R10).
  static const textWait = Duration(seconds: 10);
  static const noteWait = Duration(seconds: 30);

  /// An older warning makes no sound any more.
  static const signalTime = Duration(seconds: 30);

  /// A message that is older when it comes had a push already (`push_after_s` of the server).
  static const pushTime = Duration(seconds: 10);

  /// When a voice note could not be sent although there is a connection.
  static const uploadAgainAfter = Duration(seconds: 5);

  /// Without an answer for this long, my message says "Not sent".
  static const sendWait = Duration(seconds: 30);

  /// "Call ended" stays on the page for this long.
  static const callEndTime = Duration(seconds: 2);

  /// The reason is a whole sentence.
  static const deafEndTime = Duration(seconds: 6);

  /// Between two tries to get into the sound of a call.
  static const joinWait = Duration(seconds: 2);

  /// So long the notice shows after a break.
  static const noticeTime = Duration(seconds: 5);

  /// "typing" ends by itself when the end gets lost.
  static const typingWait = Duration(seconds: 6);

  static const _uuid = Uuid();

  late Backend _backend;
  Keeper? _keeper;
  final _known = <String>{};
  final _toAcknowledge = <String>[];
  bool _acknowledging = false;
  final _readSent = <String, int>{};
  final _feedback = <String, SendFeedback>{};
  final _saved = <String, Completer<void>>{};
  final _timers = <String, Timer>{};

  /// Calls that ended here. The server may still say something older about them.
  final _endedCalls = <String>{};

  /// The server does not know yet that these ended.
  final _callsToEnd = <String>{};
  int _callNumber = 0;

  /// The call whose sound this phone wants.
  String? _joined;
  late CallAudio _audio;

  /// How far the clock of the server is ahead of this phone (rule R6).
  Duration _ahead = Duration.zero;

  @override
  StoreData build() {
    final backend = _backend = ref.watch(backendProvider);
    _audio = ref.watch(callAudioProvider);
    _joined = null;
    _keeper = null;
    _known.clear();
    _toAcknowledge.clear();
    _acknowledging = false;
    _readSent.clear();
    _feedback.clear();
    _sounds.clear();
    _fetching.clear();
    _noSound.clear();
    _uploading.clear();
    _fetchesAll = false;
    _saved.clear();
    _callsToEnd.clear();
    _endedCalls.clear();
    void online() => _onOnline(backend.online.value);
    final messages = backend.messages.listen(_onMessage);
    backend.online.addListener(online);
    ref.onDispose(() {
      backend.online.removeListener(online);
      unawaited(messages.cancel());
      unawaited(_audio.leave());
      for (final timer in _timers.values) {
        timer.cancel();
      }
      _timers.clear();
    });
    if (ref.watch(accountHereProvider)) {
      final keeper = _keeper = ref.watch(keeperProvider);
      if (keeper == null) {
        backend.start();
      } else {
        listenSelf((before, after) {
          if (before != null) keeper.changed(before, after);
        });
        unawaited(_restore(keeper, backend));
      }
    }
    return const StoreData();
  }

  /// First what the phone kept, then the connection. Otherwise something new could come before the old.
  Future<void> _restore(Keeper keeper, Backend backend) async {
    final kept = await keeper.load();
    if (kept == null || !ref.mounted || !identical(backend, _backend)) return;
    final (data, known) = kept;
    _known.addAll(known);
    keeper.sounds.forEach((id, told) => _sounds[id] = _Sound(null, told: told));
    final chats = data.chats.map((id, chat) => MapEntry(id, _asNow(chat)));
    state = data.copyWith(chats: chats);
    // Nobody knows whether the server heard of it before the app was closed.
    for (final chat in chats.values) {
      if (chat.seenUpTo > 0) _readSent[chat.id] = 0;
    }
    keeper.ready();
    backend.start();
  }

  /// What was true only while the app ran.
  static Chat _asNow(Chat chat) => chat.copyWith(
    // Their decision did not come in time, or it comes again now.
    late: {
      for (final line in chat.lines)
        if (line.eventId case final event?
            when chat.facts[event]?.checked == null)
          event,
    },
  );

  // --- What the person does ---

  void send(String conversationId, String text) {
    final line = ChatLine(
      id: _uuid.v4(),
      mine: true,
      at: ref.read(clockProvider)().toUtc(),
      text: text,
      state: LineState.sending,
    );
    _change(
      conversationId,
      (chat) => chat.copyWith(lines: [...chat.lines, line]),
    );
    _sendLine(conversationId, line);
  }

  /// The voice notes whose sound is on this phone, by `note_id`.
  final _sounds = <String, _Sound>{};
  final _fetching = <String, Future<Uint8List>>{};

  /// The server has no sound for these. They are not asked for again before the next start, only when somebody taps.
  final _noSound = <String>{};
  final _uploading = <String>{};
  bool _fetchesAll = false;

  /// Throws like [Backend.noteAudio] when it is not on this phone and cannot be fetched.
  Future<Uint8List> soundOf(String noteId) async {
    if (_sounds[noteId] case final here?) {
      final sound = here.now ?? await _keeper?.sound(noteId);
      if (sound != null) return sound;
    }
    return _fetch(noteId);
  }

  Future<Uint8List> _fetch(String noteId) =>
      _fetching[noteId] ??= _fetchNow(noteId).whenComplete(() {
        _fetching.remove(noteId);
      });

  Future<Uint8List> _fetchNow(String noteId) async {
    final backend = _backend;
    final sound = await backend.noteAudio(noteId);
    if (ref.mounted && identical(backend, _backend) && _keeper != null) {
      if (_keepSound(noteId, sound, told: false)) {
        unawaited(_tellReceived(noteId));
      }
    }
    return sound;
  }

  /// Whether it goes into the file.
  bool _keepSound(String noteId, Uint8List sound, {required bool told}) {
    final here = _sounds[noteId] = _Sound(sound, told: told);
    final keeper = _keeper;
    if (keeper == null || !keeper.addSound(noteId, sound, told: told)) {
      return false;
    }
    // From then on it is read from the file.
    unawaited(keeper.saved().then((_) => here.now = null));
    return true;
  }

  /// Only after it is saved: then the server deletes its copy.
  Future<void> _tellReceived(String noteId) async {
    final backend = _backend;
    await _keeper?.saved();
    if (!ref.mounted || !identical(backend, _backend)) return;
    try {
      await backend.noteReceived(noteId);
    } on OfflineException {
      // The next connection says it again.
      return;
    } on BackendException {
      return;
    }
    if (!ref.mounted || !identical(backend, _backend)) return;
    _sounds[noteId]?.told = true;
    _keeper?.changeSound(noteId, told: true);
  }

  /// Gets the sound of every voice note that came, one after the other, so that it can be heard without a connection.
  Future<void> _fetchAll() async {
    if (_keeper == null || _fetchesAll) return;
    _fetchesAll = true;
    final backend = _backend;
    try {
      while (true) {
        final noteId = _nextToFetch();
        if (noteId == null) return;
        try {
          await _fetch(noteId);
        } on BackendException {
          _noSound.add(noteId);
        }
        if (!ref.mounted || !identical(backend, _backend)) return;
      }
    } on OfflineException {
      // The next connection goes on.
    } finally {
      if (ref.mounted && identical(backend, _backend)) _fetchesAll = false;
    }
  }

  String? _nextToFetch() {
    for (final chat in state.chats.values) {
      for (final line in chat.lines) {
        final id = line.note?.noteId;
        if (id == null || line.mine) continue;
        if (!_sounds.containsKey(id) && !_noSound.contains(id)) return id;
      }
    }
    return null;
  }

  void sendNote(String conversationId, double seconds, Uint8List sound) {
    final id = _uuid.v4();
    _keepSound(id, sound, told: true);
    final line = ChatLine(
      id: id,
      mine: true,
      at: ref.read(clockProvider)().toUtc(),
      // The server gives the real name of the note.
      note: VoiceNote(noteId: id, durationS: seconds),
      state: LineState.sending,
    );
    _change(
      conversationId,
      (chat) => chat.copyWith(lines: [...chat.lines, line]),
    );
    _sendLine(conversationId, line);
  }

  void sendAgain(String conversationId, String id) {
    _changeLine(conversationId, id, (line) => line.inState(LineState.sending));
    final line = state.chats[conversationId]!.lines.firstWhere(
      (line) => line.id == id,
    );
    _sendLine(conversationId, line);
  }

  /// The chat is on the screen now, up to its last message.
  void markSeen(String conversationId) {
    final chat = state.chats[conversationId];
    if (chat == null) return;
    var last = chat.seenUpTo;
    for (final line in chat.lines) {
      if (!line.mine && (line.seq ?? 0) > last) last = line.seq!;
    }
    if (last > chat.seenUpTo) {
      _change(conversationId, (chat) => chat.copyWith(seenUpTo: last));
    }
    _sendRead(conversationId, last);
  }

  void typing(String conversationId, {required bool on}) =>
      _backend.send(SendTyping(conversationId: conversationId, on: on));

  void hideWarning(String conversationId) =>
      _change(conversationId, (chat) => chat.copyWith(hidden: true));

  void showWarning(String conversationId) =>
      _change(conversationId, (chat) => chat.copyWith(hidden: false));

  /// Blocks at once on the screen. When the server cannot be reached or says no, it takes that back and throws.
  /// [from] is the warning that led to it.
  Future<void> block(String accountId, {Decision? from}) => _setBlocked(
    accountId,
    blocked: true,
    ask: () => _backend.block(
      accountId,
      Block(cardId: from?.cardId, revision: from?.revision),
    ),
  );

  Future<void> unblock(String accountId) => _setBlocked(
    accountId,
    blocked: false,
    ask: () => _backend.unblock(accountId),
  );

  Future<void> _setBlocked(
    String accountId, {
    required bool blocked,
    required Future<void> Function() ask,
  }) async {
    final backend = _backend;
    _showBlocked(accountId, blocked: blocked);
    try {
      await ask();
    } on Exception {
      if (ref.mounted && identical(backend, _backend)) {
        _showBlocked(accountId, blocked: !blocked);
      }
      rethrow;
    }
  }

  void _showBlocked(String accountId, {required bool blocked}) {
    final person = state.people[accountId];
    if (person == null) return;
    state = state.copyWith(
      people: {
        ...state.people,
        accountId: person.copyWith(blocked: blocked),
      },
    );
  }

  // These throw when the server cannot be reached or says no.

  /// Somebody new is not in [StoreData.people] before they are saved or get a chat.
  Future<Contact> findPerson(String email) async {
    final person = await _backend.findPerson(email);
    return state.people[person.accountId] ??
        Contact(
          accountId: person.accountId,
          displayName: person.displayName,
          savedName: null,
          verifiedBusiness: person.verifiedBusiness,
          officialDomains: const [],
          blocked: false,
          conversationId: null,
        );
  }

  Future<Contact> savePerson(Contact person, String name) => _changePerson(
    person.saved
        ? _backend.renameContact(person.accountId, name)
        : _backend.saveContact(
            NewContact(accountId: person.accountId, savedName: name),
          ),
  );

  /// The chat stays. The person counts as somebody unknown again.
  Future<Contact> removePerson(String accountId) =>
      _changePerson(_backend.removeContact(accountId));

  Future<Contact> _changePerson(Future<Contact> request) async {
    final backend = _backend;
    final person = await request;
    if (ref.mounted && identical(backend, _backend)) _showPerson(person);
    return person;
  }

  /// The id of my chat with this person. It is made when there is none.
  Future<String> chatWith(Contact person) async {
    for (final chat in state.chats.values) {
      if (chat.accountId == person.accountId) return chat.id;
    }
    final backend = _backend;
    final conversation = await backend.openConversation(person.accountId);
    if (ref.mounted && identical(backend, _backend)) {
      if (!state.people.containsKey(person.accountId)) _showPerson(person);
      _showConversation(conversation);
    }
    return conversation.conversationId;
  }

  void _showPerson(Contact person) => state = state.copyWith(
    people: {...state.people, person.accountId: person},
  );

  void _showConversation(Conversation conversation) => _change(
    conversation.conversationId,
    (chat) => chat.copyWith(
      accountId: conversation.accountId,
      deliveredUpTo: max(chat.deliveredUpTo, conversation.deliveredUpTo),
      readUpTo: max(chat.readUpTo, conversation.readUpTo),
    ),
  );

  Future<void> agree(String version) async =>
      _showMe(await _backend.consent(version));

  Future<void> changeName(String name) async {
    _showMe(await _backend.changeName(name));
    // The name is the last step of joining. Before it the server gives no contacts and no chats.
    if (ref.mounted && !state.loaded) unawaited(_load());
  }

  void _showMe(Profile me) {
    if (ref.mounted) state = state.copyWith(me: me);
  }

  /// Opens the page of the call with the notice. Nothing is sent before [acceptNotice]. Does nothing while another call
  /// runs.
  void startCall(String conversationId) {
    if (state.call != null && !state.call!.over) return;
    _stop('call end');
    final call = CurrentCall(
      number: ++_callNumber,
      conversationId: conversationId,
      incoming: false,
    );
    state = state.copyWith(call: () => call);
  }

  /// Picks up. The notice shows at once, and [acceptNotice] waits until the server knows.
  Future<void> answerCall() async {
    final call = state.call;
    if (call == null || !call.incoming || call.state != CallState.ringing) {
      return;
    }
    _changeCall((call) => call.copyWith(state: CallState.answered));
    final backend = _backend;
    final answer = _answering = backend.answerCall(call.callId!);
    try {
      await answer;
    } on OfflineException {
      if (_isNow(call, backend)) {
        _changeCall((call) => call.copyWith(state: CallState.ringing));
      }
    } on BackendException {
      if (_isNow(call, backend)) _callOver();
    }
  }

  Future<CallState>? _answering;

  Future<void> acceptNotice() async {
    final call = state.call;
    if (call == null || !call.noticeOpen) return;
    final starts = call.notStarted;
    _changeCall((call) => call.copyWith(noticeOk: true));
    if (starts) return _place(state.call!);
    final backend = _backend;
    if (!await _mayListen(call, backend)) {
      if (_isNow(call, backend)) endCall(deaf: true);
      return;
    }
    try {
      await _answering;
      await backend.acceptNotice(call.callId!, accept: true);
    } on OfflineException {
      // The question comes back.
      if (_isNow(call, backend)) {
        _changeCall((call) => call.copyWith(noticeOk: false));
      }
    } on BackendException {
      if (_isNow(call, backend)) _callOver();
    }
  }

  /// "No" ends the call.
  void declineNotice() {
    final call = state.call;
    if (call == null || !call.noticeOpen) return;
    if (call.notStarted) {
      state = state.copyWith(call: () => null);
      return;
    }
    final id = call.callId!;
    _endedCalls.add(id);
    unawaited(_tellNo(id));
    _callOver(call.copyWith(endReason: EndReason.noticeDeclined));
  }

  Future<void> _tellNo(String callId) async {
    final backend = _backend;
    try {
      await _answering;
      await backend.acceptNotice(callId, accept: false);
    } on BackendException {
      // It is over already.
    } on OfflineException {
      if (ref.mounted && identical(backend, _backend)) _callsToEnd.add(callId);
    }
  }

  bool _isNow(CurrentCall call, Backend backend) =>
      ref.mounted &&
      identical(backend, _backend) &&
      state.call?.number == call.number &&
      !state.call!.over;

  /// Asked before anybody waits for this phone.
  Future<bool> _mayListen(CurrentCall call, Backend backend) async {
    try {
      return await _audio.mayListen() && _isNow(call, backend);
    } on Exception {
      return false;
    }
  }

  Future<void> _place(CurrentCall call) async {
    final backend = _backend;
    CurrentCall? mine() {
      if (!ref.mounted || !identical(backend, _backend)) return null;
      final now = state.call;
      return now?.number == call.number ? now : null;
    }

    if (!await _mayListen(call, backend)) {
      if (_isNow(call, backend)) endCall(deaf: true);
      return;
    }
    try {
      final started = await backend.startCall(
        NewCall(
          clientId: _uuid.v4(),
          conversationId: call.conversationId,
          noticeOk: true,
        ),
      );
      if (!ref.mounted || !identical(backend, _backend)) return;
      final now = mine();
      if (now == null || now.over) {
        // It was ended here before the server gave it a name.
        _endedCalls.add(started.callId);
        await _tellEnd(started.callId, ringing: true, incoming: false);
      } else if (now.callId == null) {
        state = state.copyWith(
          call: () => now.copyWith(callId: started.callId),
        );
        // Busy, for example. The message with the reason can come later than this answer, or never.
        if (started.state == CallState.ended) {
          final info = await backend.callInfo(started.callId);
          if (mine() case final now? when !now.over) {
            _callOver(now.copyWith(endReason: info.endReason));
          }
        }
      }
    } on OfflineException {
      if (mine() case final now? when !now.over) {
        _callOver(now.copyWith(offline: true));
      }
    } on BackendException {
      if (mine() case final now? when !now.over) _callOver(now);
    }
  }

  /// [deaf]: the phone does not let EDRAK use the microphone.
  void endCall({bool deaf = false}) {
    final call = state.call;
    if (call == null || call.over) return;
    if (call.notStarted) return declineNotice();
    if (call.callId case final id?) {
      _endedCalls.add(id);
      unawaited(
        _tellEnd(
          id,
          ringing: call.state == CallState.ringing,
          incoming: call.incoming,
        ),
      );
    }
    _callOver(call.copyWith(endReason: EndReason.hungUp, deaf: deaf));
  }

  /// It was declined while the app knew nothing of it. News about it can still come.
  void forgetCall(String callId) => _endedCalls.add(callId);

  void switchSpeaker() {
    _changeCall((call) => call.copyWith(speaker: !call.speaker));
    if (state.call case final call?) {
      unawaited(_quietly(_audio.speaker(on: call.speaker)));
    }
  }

  void hideCallWarning() => _changeCall((call) => call.copyWith(hidden: true));

  void showCallWarning() => _changeCall((call) => call.copyWith(hidden: false));

  void switchMute() {
    _changeCall((call) => call.copyWith(muted: !call.muted));
    if (state.call case final call?) {
      unawaited(_quietly(_audio.mute(on: call.muted)));
    }
  }

  /// The call goes on, also when the phone refuses this.
  static Future<void> _quietly(Future<void> work) async {
    try {
      await work;
    } on Object {
      // Its sound says so itself when it is lost.
    }
  }

  void _changeCall(CurrentCall Function(CurrentCall call) change) {
    final call = state.call;
    if (call != null) state = state.copyWith(call: () => change(call));
  }

  /// Shows the end for a moment, then there is no call.
  void _callOver([CurrentCall? last]) {
    final call = (last ?? state.call!).copyWith(
      state: CallState.ended,
      checked: false,
    );
    state = state.copyWith(call: () => call);
    _joined = null;
    unawaited(_quietly(_audio.leave()));
    _start('call end', call.deaf ? deafEndTime : callEndTime, () {
      if (state.call?.number == call.number) {
        state = state.copyWith(call: () => null);
      }
    });
  }

  /// The other person must not wait in a call that ended here, so this is asked again after a break.
  Future<void> _tellEnd(
    String callId, {
    required bool ringing,
    required bool incoming,
  }) async {
    final backend = _backend;
    try {
      if (ringing) {
        try {
          await (incoming
              ? backend.declineCall(callId)
              : backend.cancelCall(callId));
          return;
        } on BackendException {
          // Somebody picked up at the same moment.
        }
      }
      await backend.endCall(callId);
    } on BackendException {
      // It is over already.
    } on OfflineException {
      if (ref.mounted && identical(backend, _backend)) _callsToEnd.add(callId);
    }
  }

  void seeAlerts() {
    if (state.alerts.every((alert) => alert.seen)) return;
    state = state.copyWith(
      alerts: [
        for (final alert in state.alerts) Alert(alert.decision, seen: true),
      ],
    );
  }

  /// Goes out again after a break, until the server says that it is saved.
  /// Ends when it is saved.
  Future<void> feedback(
    Decision decision,
    FeedbackKind kind, {
    String? slotId,
  }) {
    final feedback = SendFeedback(
      clientId: _uuid.v4(),
      cardId: decision.cardId,
      revision: decision.revision,
      slotId: slotId,
      kind: kind,
      // By the clock of the server. The pilot measures how fast a warning comes, and a phone can be seconds wrong.
      at: ref.read(clockProvider)().add(_ahead).toUtc(),
    );
    _feedback[feedback.clientId] = feedback;
    _backend.send(feedback);
    final saved = _saved[feedback.clientId] = Completer();
    // Nobody waits for most of them, and then a refused one is no error.
    return saved.future..ignore();
  }

  /// The reports end when the server has saved them, and throw when it did not.
  Future<void> reportPerson(
    String accountId,
    ReportReason reason, {
    required String clientId,
  }) => _backend.report(
    Report(
      clientId: clientId,
      kind: ReportKind.person,
      reason: reason,
      accountId: accountId,
    ),
  );

  /// With a decision it is feedback about that decision. Only a message that never got one needs a report.
  Future<void> reportMissedScam(
    String conversationId,
    String eventId, {
    required String clientId,
  }) async {
    final decision = state.chats[conversationId]?.facts[eventId];
    if (decision != null) {
      if (!state.online) throw const OfflineException();
      return feedback(decision, FeedbackKind.reportMissedScam);
    }
    return _backend.report(
      Report(
        clientId: clientId,
        kind: ReportKind.missedScam,
        reason: ReportReason.scam,
        conversationId: conversationId,
        eventId: eventId,
      ),
    );
  }

  // --- What the back end says ---

  void _onOnline(bool online) {
    state = state.copyWith(online: online);
    if (!online) {
      // Nobody can say that they still type, and "Not sent" would be wrong while there is no connection.
      for (final chat in state.chats.values.where((chat) => chat.typing)) {
        _change(chat.id, (chat) => chat.copyWith(typing: false));
      }
      _timers.keys
          .where((key) => key.startsWith('send '))
          .toList()
          .forEach(_stop);
      if (!_audio.tellsBreaks) _callBreaks();
      return;
    }
    if (!_audio.tellsBreaks) _callFlows();
    unawaited(_load(all: true));
    for (final chat in state.chats.values) {
      for (final line in chat.lines) {
        if (line.state == LineState.sending) _sendLine(chat.id, line);
      }
      // What was sent last can be lost with the connection. A second time changes nothing.
      if (_readSent.containsKey(chat.id)) {
        _readSent[chat.id] = 0;
        _sendRead(chat.id, chat.seenUpTo);
      }
    }
    for (final MapEntry(key: id, value: sound) in _sounds.entries) {
      if (!sound.told) unawaited(_tellReceived(id));
    }
    unawaited(_fetchAll());
    _feedback.values.forEach(_backend.send);
    final toEnd = [..._callsToEnd];
    _callsToEnd.clear();
    for (final id in toEnd) {
      unawaited(_tellEnd(id, ringing: false, incoming: false));
    }
    // It may have ended during the break.
    if (state.call case CurrentCall(:final callId?, over: false)) {
      unawaited(
        _ask(() => _backend.callInfo(callId), (info) {
          final call = state.call;
          if (info.state != CallState.ended || call?.callId != callId) return;
          if (!call!.over) {
            _callOver(call.copyWith(endReason: info.endReason));
          }
        }),
      );
    }
  }

  void _onMessage(ServerMessage message) {
    switch (message) {
      case ServerItem():
        final id = message.itemId;
        if (!_known.contains(id)) {
          _onItem(message);
          _known.add(id);
          _keeper?.item(id);
        }
        unawaited(_acknowledge(id));
      case Accepted():
        _onAccepted(message);
      case Rejected(:final clientId, :final code):
        if (_feedback.remove(clientId) == null) {
          _fail(clientId);
        } else {
          // Only a report waits for it. Of the rest nobody needs to know.
          _saved.remove(clientId)?.completeError(BackendException(code.name));
        }
      case ChatStatus():
        _change(
          message.conversationId,
          // An older one can come late, but nobody unreads a message.
          (chat) => chat.copyWith(
            deliveredUpTo: max(chat.deliveredUpTo, message.deliveredUpTo),
            readUpTo: max(chat.readUpTo, message.readUpTo),
          ),
        );
      case Typing(:final conversationId, :final on):
        _change(conversationId, (chat) => chat.copyWith(typing: on));
        final key = 'typing $conversationId';
        _stop(key);
        if (on) {
          _start(key, typingWait, () {
            _change(conversationId, (chat) => chat.copyWith(typing: false));
          });
        }
      case FeedbackSaved(:final clientId):
        _feedback.remove(clientId);
        _saved.remove(clientId)?.complete();
      case PartsChanged(:final parts):
        final checksCallsNow =
            parts.calls == PartState.on && state.parts.calls != PartState.on;
        state = state.copyWith(parts: parts);
        // They were told that this call is not checked. Now it is.
        if (checksCallsNow) _noticeAgain();
      case SignedOut(:final why):
        state = state.copyWith(signedOut: why);
      case CallUpdate():
        _onCallUpdate(message);
      case Ready(:final serverTime):
        _ahead = serverTime.difference(ref.read(clockProvider)());
      case Pong() || ServerError():
        break;
    }
  }

  /// Only after it is saved: then the server deletes its copy. After a long break many come together, and they are
  /// acknowledged together.
  Future<void> _acknowledge(String itemId) async {
    _toAcknowledge.add(itemId);
    if (_acknowledging) return;
    _acknowledging = true;
    final backend = _backend;
    while (_toAcknowledge.isNotEmpty) {
      // What comes while these are being saved is not saved yet, and waits for the next turn.
      final ids = [..._toAcknowledge];
      _toAcknowledge.clear();
      await _keeper?.saved();
      if (!ref.mounted || !identical(backend, _backend)) return;
      // Without a connection they come again, and then they are known.
      backend.send(Ack(itemIds: ids));
    }
    _acknowledging = false;
  }

  void _onItem(ServerItem item) {
    switch (item) {
      case MessageItem():
        _onNewMessage(item);
      case DecisionItem(:final decision):
        _onDecision(decision);
      case CallItem():
        state = state.copyWith(
          calls: [...state.calls, item]
            ..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
        );
        final chat = state.chats[item.conversationId];
        if (chat == null || state.personOf(chat) == null) unawaited(_load());
      case ContactGoneItem(:final accountId):
        state = state.copyWith(gone: {...state.gone, accountId});
      case UnknownItem():
        break;
    }
  }

  void _onNewMessage(MessageItem item) {
    final line = ChatLine(
      id: item.eventId,
      mine: false,
      at: item.sentAt,
      eventId: item.eventId,
      seq: item.seq,
      text: item.text,
      note: item.note,
    );
    _stop('typing ${item.conversationId}');
    _change(
      item.conversationId,
      (chat) => chat.copyWith(
        accountId: item.from,
        lines: _inOrder([...chat.lines, line]),
        typing: false,
      ),
    );
    if (!state.people.containsKey(item.from)) unawaited(_load());
    _waitForCheck(
      item.conversationId,
      item.eventId,
      item.note == null ? textWait : noteWait,
    );
    if (item.note != null) unawaited(_fetchAll());
    _tellPhone(item);
  }

  /// The connection stays open during a call, also when the app is not on the screen. Then the server sends no push, and
  /// the app itself says that there is a new message.
  void _tellPhone(MessageItem item) {
    final app = WidgetsBinding.instance.lifecycleState;
    if (app != AppLifecycleState.hidden && app != AppLifecycleState.paused) {
      return;
    }
    final now = ref.read(clockProvider)().add(_ahead);
    if (now.difference(item.sentAt) > pushTime) return;
    final chat = state.chats[item.conversationId]!;
    unawaited(
      ref
          .read(pushesProvider)
          .show(item.conversationId, warned: chat.warnsUnseen),
    );
  }

  void _onAccepted(Accepted answer) {
    _stop('send ${answer.clientId}');
    final chat = _chatOf(answer.clientId);
    if (chat == null) return;
    _change(
      chat.id,
      (chat) => chat.copyWith(
        lines: _inOrder([
          for (final line in chat.lines)
            line.id == answer.clientId ? line.accepted(answer) : line,
        ]),
      ),
    );
    _waitForCheck(chat.id, answer.eventId, textWait);
  }

  void _onDecision(Decision decision) {
    final before = state.chats[decision.conversationId]?.current;
    final newest = before == null || decision.decisionSeq > before.decisionSeq;
    final news = before == null || newest && _isNews(before, decision);
    _change(decision.conversationId, (chat) {
      final facts = chat.facts[decision.eventId];
      final aboutMessage =
          decision.checked != null &&
          (facts == null || decision.decisionSeq > facts.decisionSeq);
      return chat.copyWith(
        facts: aboutMessage
            ? {...chat.facts, decision.eventId: decision}
            : chat.facts,
        current: newest ? decision : chat.current,
        hidden: chat.hidden && !news,
      );
    });
    if (newest) {
      _warnInCall(decision, news: news);
      _signal(decision);
    }
    if (decision.checked != null) _stop('check ${decision.eventId}');
    if (newest &&
        decision.level != Level.safe &&
        !state.alerts.any((alert) => _isKnown(alert.decision, decision))) {
      state = state.copyWith(alerts: [Alert(decision), ...state.alerts]);
    }
  }

  /// Not for something old, as after a long break: the card stands there anyway. The other person must not hear it, so
  /// there is no sound while a voice note is recorded. A call has a tone of its own (rule R4).
  void _signal(Decision decision) {
    final ui = decision.ui;
    if (decision.level.index < Level.warn.index || !(ui.sound || ui.vibrate)) {
      return;
    }
    final now = ref.read(clockProvider)().add(_ahead);
    if (now.difference(decision.decidedAt) > signalTime) return;
    final signal = ref.read(warningSignalProvider);
    if (state.call case CurrentCall(over: false, :final callId?)) {
      final here = state.call?.conversationId == decision.conversationId;
      unawaited(
        signal.giveInCall(
          callId,
          title: here ? Texts.hangUp : Texts.warningElsewhere,
          line: here ? Texts.theyWant(askOf(decision).thing) : '',
          sound: ui.sound,
          vibrate: ui.vibrate,
          fill: here && ui.fullScreen,
        ),
      );
      return;
    }
    final heard = ref.read(noteMicrophoneProvider).listens;
    unawaited(signal.give(sound: ui.sound && !heard, vibrate: ui.vibrate));
  }

  void _warnInCall(Decision decision, {required bool news}) {
    final call = state.call;
    if (call == null ||
        call.over ||
        call.conversationId != decision.conversationId ||
        decision.level.index < Level.warn.index) {
      return;
    }
    _changeCall(
      (call) => call.copyWith(
        warning: decision,
        hidden: call.hidden && call.warning != null && !news,
      ),
    );
  }

  /// A closed card opens again when the level rises, when a request at WARN appears that was not there before, and when
  /// the rules ask for a sound (`docs/reference/PHONE_API_poc.md`, section 3).
  static bool _isNews(Decision before, Decision now) {
    if (now.level.index > before.level.index || now.ui.sound) return true;
    Set<String> open(Decision decision) => {
      for (final slot in decision.slots)
        if (slot.level.index >= Level.warn.index) slot.slotId,
    };
    return open(now).difference(open(before)).isNotEmpty;
  }

  /// The first reason of a chat can go back and forth between two requests. Each of them gets one row a day.
  static bool _isKnown(Decision row, Decision now) =>
      row.conversationId == now.conversationId &&
      now.decidedAt.difference(row.decidedAt) < const Duration(days: 1) &&
      row.level == now.level &&
      row.reason?.template == now.reason?.template &&
      row.reason?.facts['object_type'] == now.reason?.facts['object_type'] &&
      // What was handed over is a list.
      '${row.reason?.facts['objects']}' == '${now.reason?.facts['objects']}';

  /// A chat is open. The server is asked for its newest decision, because this phone can have missed it: decisions wait
  /// for a phone only for a while, and a new phone starts without them.
  Future<void> lookAt(String conversationId) => _ask(
    () => _backend.protection(conversationId),
    (decision) => decision == null ? null : _onDecision(decision),
  );

  void _onCallUpdate(CallUpdate update) {
    if (_endedCalls.contains(update.callId)) return;
    var call = state.call;
    // Somebody calls while I still read the notice of my own call. That one does not exist yet.
    if (call?.notStarted ?? false) call = null;
    final mine =
        call != null &&
        !call.over &&
        (call.callId == update.callId ||
            // The first news about a call that I just started can be faster than the answer.
            call.callId == null &&
                call.conversationId == update.conversationId);
    if (!mine) {
      // Only what rings is new here. The app was closed in the middle of any other one, and the server ends it.
      if (update.state != CallState.ringing || call != null && !call.over) {
        return;
      }
      _stop('call end');
      _answering = null;
      call = CurrentCall(
        number: ++_callNumber,
        conversationId: update.conversationId,
        incoming: true,
      );
      final chat = state.chats[update.conversationId];
      if (chat == null || state.personOf(chat) == null) unawaited(_load());
    }
    final now = call.copyWith(
      callId: update.callId,
      state: update.state,
      checked: update.checked,
      connectedAt:
          update.state == CallState.connected && call.connectedAt == null
          ? ref.read(clockProvider)()
          : null,
      endReason: update.endReason,
    );
    if (update.state == CallState.ended) {
      _endedCalls.add(update.callId);
      _callOver(now);
      return;
    }
    state = state.copyWith(call: () => now);
    // `connecting` itself can get lost in a break of the connection.
    final open =
        update.state == CallState.connecting ||
        update.state == CallState.connected;
    if (open && _joined != update.callId) unawaited(_join(update.callId));
  }

  /// Gets into the sound, again after it was lost, for as long as the server lets the call go on.
  Future<void> _join(String callId) async {
    final backend = _backend;
    final audio = _audio;
    _joined = callId;
    bool here() =>
        ref.mounted && identical(backend, _backend) && _joined == callId;

    while (here()) {
      try {
        final access = await backend.joinCall(callId);
        if (!here()) return;
        final call = state.call!;
        await audio.join(
          access,
          muted: call.muted,
          speaker: call.speaker,
          onChange: (sound) {
            if (here()) _onSound(callId, sound);
          },
        );
        if (!here()) return await _quietly(audio.leave());
        // Pressed while it joined.
        if (state.call case final now?) {
          if (now.muted != call.muted) await audio.mute(on: now.muted);
          if (now.speaker != call.speaker) await audio.speaker(on: now.speaker);
        }
        return _callFlows();
      } on BackendException {
        // The server knows no such call any more.
        if (here()) endCall();
        return;
      } on Exception {
        await Future<void>.delayed(joinWait);
      }
    }
  }

  void _onSound(String callId, CallSound sound) {
    switch (sound) {
      case CallSound.flows:
        _callFlows();
      case CallSound.breaks:
        _callBreaks();
      case CallSound.lost:
        // When the server closed the room, its message comes too.
        _callBreaks();
        _start('call join', joinWait, () {
          if (_joined == callId) unawaited(_join(callId));
        });
    }
  }

  void _callBreaks() {
    if (state.call?.state != CallState.connected) return;
    _changeCall((call) => call.copyWith(reconnecting: true));
  }

  void _callFlows() {
    if (!(state.call?.reconnecting ?? false)) return;
    _changeCall((call) => call.copyWith(reconnecting: false));
    _noticeAgain();
  }

  /// Rule R3: after a break the text shows again, and no tap is needed.
  void _noticeAgain() {
    if (state.call?.state != CallState.connected) return;
    _changeCall((call) => call.copyWith(noticeAgain: true));
    _start(
      'call notice',
      noticeTime,
      () => _changeCall((call) => call.copyWith(noticeAgain: false)),
    );
  }

  // --- Requests ---

  bool _loading = false;
  bool _loadAgain = false;

  /// The people and the chats, and with [all] also my name and the parts that check. Without a connection it waits for
  /// the next one.
  Future<void> _load({bool all = false}) async {
    if (all) {
      unawaited(_ask(_backend.profile, (me) => state = state.copyWith(me: me)));
      unawaited(
        _ask(
          _backend.config,
          (config) =>
              state = state.copyWith(parts: config.parts, config: config),
        ),
      );
    }
    if (_loading) {
      _loadAgain = true;
      return;
    }
    _loading = true;
    await Future.wait([
      _ask(_backend.contacts, (people) {
        // Whoever deleted their account is not in this answer. Their name stays with the chat on this phone.
        state = state.copyWith(
          people: {
            ...state.people,
            for (final person in people) person.accountId: person,
          },
        );
      }),
      _ask(_backend.conversations, (conversations) {
        conversations.forEach(_showConversation);
        state = state.copyWith(loaded: true);
      }),
    ]);
    _loading = false;
    if (_loadAgain && ref.mounted) {
      _loadAgain = false;
      await _load();
    }
  }

  Future<void> _ask<T>(
    Future<T> Function() request,
    void Function(T answer) then,
  ) async {
    final backend = _backend;
    try {
      final answer = await request();
      // Another script may be playing by now.
      if (ref.mounted && identical(backend, _backend)) then(answer);
    } on OfflineException {
      // The next connection asks again.
    } on BackendException {
      // Nothing to show: the screens keep what they have.
    }
  }

  // --- Small parts ---

  void _change(String conversationId, Chat Function(Chat chat) change) {
    final chat = state.chats[conversationId] ?? Chat(conversationId);
    state = state.copyWith(
      chats: {...state.chats, conversationId: change(chat)},
    );
  }

  void _changeLine(
    String conversationId,
    String id,
    ChatLine Function(ChatLine line) change,
  ) => _change(
    conversationId,
    (chat) => chat.copyWith(
      lines: [
        for (final line in chat.lines) line.id == id ? change(line) : line,
      ],
    ),
  );

  Chat? _chatOf(String lineId) {
    for (final chat in state.chats.values) {
      if (chat.lines.any((line) => line.id == lineId)) return chat;
    }
    return null;
  }

  static List<ChatLine> _inOrder(List<ChatLine> lines) {
    final sent = lines.where((line) => line.seq != null).toList()
      ..sort((a, b) => a.seq!.compareTo(b.seq!));
    return [...sent, ...lines.where((line) => line.seq == null)];
  }

  Future<void> _uploadNote(String conversationId, ChatLine line) async {
    final backend = _backend;
    final note = line.note!;
    _stop('send ${line.id}');
    // It is on its way already.
    if (!_uploading.add(line.id)) return;
    try {
      final here = _sounds[note.noteId];
      final sound = here?.now ?? await _keeper?.sound(note.noteId);
      if (!ref.mounted || !identical(backend, _backend)) return;
      if (sound == null) return _fail(line.id);
      final sent = await backend.sendNote(
        NewNote(
          clientId: line.id,
          conversationId: conversationId,
          durationS: note.durationS,
          sha256: '${sha256.convert(sound)}',
        ),
        sound,
      );
      if (!ref.mounted || !identical(backend, _backend)) return;
      // From now on it has the name that the server gave it.
      _sounds.remove(note.noteId);
      _sounds[sent.noteId] = here!;
      _keeper?.changeSound(note.noteId, name: sent.noteId);
      final answer = Accepted(
        clientId: line.id,
        eventId: sent.eventId,
        seq: sent.seq,
        at: line.at,
      );
      _change(
        conversationId,
        (chat) => chat.copyWith(
          lines: _inOrder([
            for (final one in chat.lines)
              one.id == line.id
                  ? one.accepted(
                      answer,
                      note: VoiceNote(
                        noteId: sent.noteId,
                        durationS: note.durationS,
                      ),
                    )
                  : one,
          ]),
        ),
      );
      _waitForCheck(conversationId, sent.eventId, noteWait);
    } on OfflineException {
      // It goes out again with the next connection. When only this request broke, there is no next one.
      if (ref.mounted && identical(backend, _backend) && backend.online.value) {
        _start(
          'send ${line.id}',
          uploadAgainAfter,
          () => unawaited(_uploadNote(conversationId, line)),
        );
      }
    } on BackendException {
      if (ref.mounted && identical(backend, _backend)) _fail(line.id);
    } finally {
      if (ref.mounted && identical(backend, _backend)) {
        _uploading.remove(line.id);
      }
    }
  }

  void _sendLine(String conversationId, ChatLine line) {
    if (line.note != null) {
      unawaited(_uploadNote(conversationId, line));
      return;
    }
    final sent = _backend.send(
      SendMessage(
        clientId: line.id,
        conversationId: conversationId,
        text: line.text!,
      ),
    );
    if (sent) _start('send ${line.id}', sendWait, () => _fail(line.id));
  }

  void _fail(String lineId) {
    _stop('send $lineId');
    final chat = _chatOf(lineId);
    if (chat == null) return;
    _changeLine(chat.id, lineId, (line) => line.inState(LineState.failed));
  }

  void _sendRead(String conversationId, int upToSeq) {
    if (upToSeq <= (_readSent[conversationId] ?? 0)) return;
    final read = Read(conversationId: conversationId, upToSeq: upToSeq);
    // 0 means: still to send.
    _readSent[conversationId] = _backend.send(read) ? upToSeq : 0;
  }

  void _waitForCheck(String conversationId, String eventId, Duration time) {
    final facts = state.chats[conversationId]?.facts[eventId];
    if (facts?.checked != null) return;
    _start('check $eventId', time, () {
      _change(
        conversationId,
        (chat) => chat.copyWith(late: {...chat.late, eventId}),
      );
    });
  }

  void _start(String key, Duration time, void Function() then) {
    _stop(key);
    _timers[key] = Timer(time, () {
      _timers.remove(key);
      then();
    });
  }

  void _stop(String key) => _timers.remove(key)?.cancel();
}

class _Sound {
  _Sound(this.now, {required this.told});

  /// Until it is in the file. Without a file it stays here.
  Uint8List? now;

  /// The server knows that it is on this phone.
  bool told;
}
