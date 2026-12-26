import 'package:edrak/data/local/current_call.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/parts.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/texts.dart';

enum LineState { sending, failed, sent }

/// One message of a chat, mine or theirs.
class ChatLine {
  const ChatLine({
    required this.id,
    required this.mine,
    required this.at,
    this.eventId,
    this.seq,
    this.text,
    this.note,
    this.state = LineState.sent,
  });

  /// Mine: the `client_id`. Theirs: the `event_id`.
  final String id;
  final bool mine;
  final DateTime at;

  /// These two are missing until the server accepted my message.
  final String? eventId;
  final int? seq;

  /// One of the two is there.
  final String? text;
  final VoiceNote? note;
  final LineState state;

  ChatLine accepted(Accepted answer, {VoiceNote? note}) => ChatLine(
    id: id,
    mine: mine,
    at: answer.at,
    eventId: answer.eventId,
    seq: answer.seq,
    text: text,
    note: note ?? this.note,
  );

  ChatLine inState(LineState state) => ChatLine(
    id: id,
    mine: mine,
    at: at,
    eventId: eventId,
    seq: seq,
    text: text,
    note: note,
    state: state,
  );
}

/// Whether the words of a message were checked (rule R10).
enum CheckState { waiting, checked, notChecked }

/// Everything the phone knows about one chat.
class Chat {
  const Chat(
    this.id, {
    this.accountId,
    this.lines = const [],
    this.facts = const {},
    this.late = const {},
    this.current,
    this.hidden = false,
    this.deliveredUpTo = 0,
    this.readUpTo = 0,
    this.seenUpTo = 0,
    this.typing = false,
  });

  final String id;

  /// The other person. Missing for a moment when a decision comes before the list of chats.
  final String? accountId;

  /// In the order of `seq`; what is not sent yet comes last.
  final List<ChatLine> lines;

  /// By `event_id`: the newest decision that says something about that message itself.
  final Map<String, Decision> facts;

  /// Messages that waited too long for their decision.
  final Set<String> late;

  /// The decision with the highest `decision_seq`. It holds for the whole chat.
  final Decision? current;

  /// The person closed the warning card. The level stays.
  final bool hidden;

  /// How far the other person got and read my messages.
  final int deliveredUpTo;
  final int readUpTo;

  /// How far I read theirs.
  final int seenUpTo;
  final bool typing;

  Level get level => current?.level ?? Level.safe;
  bool get warned => level.index >= Level.warn.index;
  ChatLine? get last => lines.isEmpty ? null : lines.last;

  Iterable<ChatLine> get _unseen =>
      lines.where((line) => !line.mine && (line.seq ?? 0) > seenUpTo);

  int get unread => _unseen.length;

  /// There is a warning about a message that I have not read yet.
  bool get warnsUnseen => _unseen.any(
    (line) =>
        (facts[line.eventId]?.level ?? Level.safe).index >= Level.warn.index,
  );

  /// The words or the seconds of [line] that EDRAK marked. A later decision can mark an earlier message.
  List<Mark> marksOf(ChatLine line) => [
    ...?(_marks[facts] ??= _marksIn(facts.values))[line.eventId],
    if (current?.marks case final marks? when !_holds(current!))
      for (final mark in marks)
        if (mark.eventId == line.eventId) mark,
  ];

  /// By `event_id`, once for each new set of facts. A chat can have 5,000 of them.
  static final _marks = Expando<Map<String, List<Mark>>>();

  static Map<String, List<Mark>> _marksIn(Iterable<Decision> decisions) {
    final marks = <String, List<Mark>>{};
    for (final decision in decisions) {
      for (final mark in decision.marks ?? const <Mark>[]) {
        (marks[mark.eventId] ??= []).add(mark);
      }
    }
    return marks;
  }

  bool _holds(Decision decision) =>
      identical(facts[decision.eventId], decision);

  CheckState checkOf(ChatLine line) {
    final event = line.eventId;
    if (event == null) return CheckState.waiting;
    return switch (facts[event]?.checked) {
      true => CheckState.checked,
      false => CheckState.notChecked,
      null when late.contains(event) => CheckState.notChecked,
      null => CheckState.waiting,
    };
  }

  Chat copyWith({
    String? accountId,
    List<ChatLine>? lines,
    Map<String, Decision>? facts,
    Set<String>? late,
    Decision? current,
    bool? hidden,
    int? deliveredUpTo,
    int? readUpTo,
    int? seenUpTo,
    bool? typing,
  }) => Chat(
    id,
    accountId: accountId ?? this.accountId,
    lines: lines ?? this.lines,
    facts: facts ?? this.facts,
    late: late ?? this.late,
    current: current ?? this.current,
    hidden: hidden ?? this.hidden,
    deliveredUpTo: deliveredUpTo ?? this.deliveredUpTo,
    readUpTo: readUpTo ?? this.readUpTo,
    seenUpTo: seenUpTo ?? this.seenUpTo,
    typing: typing ?? this.typing,
  );
}

/// One row of "Recent" on Shield: the moment a chat got a new warning.
class Alert {
  const Alert(this.decision, {this.seen = false});

  final Decision decision;
  final bool seen;
}

/// What the screens show. It never changes: the store puts a new one in its place.
class StoreData {
  const StoreData({
    this.loaded = false,
    this.online = false,
    this.me,
    this.people = const {},
    this.gone = const {},
    this.chats = const {},
    this.calls = const [],
    this.call,
    this.alerts = const [],
    this.parts = const Parts(),
    this.signedOut,
    this.config,
  });

  /// The list of chats has come once. Before that nobody can say that it is empty.
  final bool loaded;
  final bool online;
  final Profile? me;

  /// By `account_id`.
  final Map<String, Contact> people;

  /// Deleted accounts.
  final Set<String> gone;

  /// By `conversation_id`.
  final Map<String, Chat> chats;

  /// Newest first.
  final List<CallItem> calls;

  /// The one that runs now, and for a moment after its end.
  final CurrentCall? call;
  final List<Alert> alerts;

  /// What the server last said. Without a connection nothing is checked: use [checking].
  final Parts parts;
  final SignedOutWhy? signedOut;

  /// Which apps the server takes. For the parts use [parts]: they can change later.
  final ServerConfig? config;

  Parts get checking => online ? parts : const Parts();

  /// The dot on Shield.
  bool get newAlert => alerts.any(
    (alert) => !alert.seen && alert.decision.level.index >= Level.warn.index,
  );

  Contact? personOf(Chat chat) => people[chat.accountId];

  StoreData copyWith({
    bool? loaded,
    bool? online,
    Profile? me,
    Map<String, Contact>? people,
    Set<String>? gone,
    Map<String, Chat>? chats,
    List<CallItem>? calls,
    CurrentCall? Function()? call,
    List<Alert>? alerts,
    Parts? parts,
    SignedOutWhy? signedOut,
    ServerConfig? config,
  }) => StoreData(
    loaded: loaded ?? this.loaded,
    online: online ?? this.online,
    me: me ?? this.me,
    people: people ?? this.people,
    gone: gone ?? this.gone,
    chats: chats ?? this.chats,
    calls: calls ?? this.calls,
    call: call == null ? this.call : call(),
    alerts: alerts ?? this.alerts,
    parts: parts ?? this.parts,
    signedOut: signedOut ?? this.signedOut,
    config: config ?? this.config,
  );
}

final _turning = RegExp('[\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]');
final _spaces = RegExp(r'[\s\p{Cc}]+', unicode: true);
final _blank = RegExp(
  r'[\p{Cc}\p{Cf}\p{Z}\u115F\u1160\u2800\u3164\uFFA0]',
  unicode: true,
);

/// A name as it is shown. Signs that nobody sees could turn it around or make it look like nothing.
String shownName(String name) {
  final seen = name.replaceAll(_turning, '').replaceAll(_spaces, ' ').trim();
  return seen.replaceAll(_blank, '').isEmpty ? Texts.noName : seen;
}

extension ContactName on Contact {
  /// My own name for the person comes first.
  String get name => shownName(savedName ?? displayName);
  bool get saved => savedName != null;

  /// Which of the five greys the picture has. The same person always gets the same one.
  int get tone => accountId.codeUnits.fold(0, (sum, unit) => sum + unit) % 5;
}
