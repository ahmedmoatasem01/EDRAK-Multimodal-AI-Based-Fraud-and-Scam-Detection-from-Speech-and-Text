import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';

import 'still_store.dart';

/// The people and messages of the approved pictures. The ids are picked so that everybody gets the grey of the picture.
Contact person(
  String id,
  String name, {
  bool saved = true,
  bool verified = false,
  bool blocked = false,
}) => Contact(
  accountId: id,
  displayName: name,
  savedName: saved ? name : null,
  verifiedBusiness: verified,
  officialDomains: const [],
  blocked: blocked,
  conversationId: 'chat-$id',
);

Decision warning({
  int seq = 1,
  Level level = Level.warn,
  String template = 'warn:request',
  Map<String, dynamic> facts = const {'object_type': 'OTP'},
  String chat = 'chat-bank',
  String event = 'e1',
  DateTime? at,
  List<Mark>? marks,
  List<MessageLink>? links,
  Help? help,
  List<Slot> slots = const [],
  List<String> badges = const [],
}) => Decision(
  conversationId: chat,
  eventId: event,
  cardId: 'card-$event',
  revision: 0,
  decisionSeq: seq,
  decidedAt: at ?? pictureTime,
  level: level,
  reason: level == Level.safe ? null : Reason(template: template, facts: facts),
  help: help,
  ui: DecisionUi(
    sound: false,
    vibrate: false,
    fullScreen: false,
    protectionNotice: false,
    badges: badges,
    showToOtherParty: false,
  ),
  slots: slots,
  text: '',
  checked: true,
  marks: marks,
  links: links,
);

ChatLine line(
  int seq,
  DateTime at,
  String? text, {
  bool mine = false,
  double? note,
  LineState state = LineState.sent,
}) => ChatLine(
  id: 'e$seq',
  eventId: 'e$seq',
  seq: seq,
  mine: mine,
  at: at,
  text: text,
  note: note == null ? null : VoiceNote(noteId: 'n$seq', durationS: note),
  state: state,
);

DateTime ago({int days = 0, int hour = 9, int minute = 0}) =>
    DateTime(2026, 12, 25 - days, hour, minute);

final bank = person('bank', 'Horizon Bank', saved: false);

final StoreData chatsOfThePicture = () {
  final people = [
    bank,
    person('e', 'Mariam Adel'),
    person('b', 'Mama'),
    person('a', 'Youssef Samir'),
    person('c', 'Horizon Bank', verified: true),
    person('d', 'Sara Fathy'),
    person('j', 'Karim Nabil'),
  ];
  Chat chat(
    String id,
    List<ChatLine> lines, {
    int seen = 9,
    bool typing = false,
    Decision? current,
  }) => Chat(
    'chat-$id',
    accountId: id,
    lines: lines,
    seenUpTo: seen,
    typing: typing,
    current: current,
  );
  final chats = [
    chat('bank', [
      line(1, ago(minute: 41), 'Send me the 6 digit code, quickly.'),
    ], current: warning()),
    chat(
      'e',
      [
        line(1, ago(minute: 11), 'Are you coming?'),
        line(2, ago(minute: 12), 'See you at 7!'),
      ],
      seen: 0,
      typing: true,
    ),
    chat('b', [line(1, ago(hour: 8, minute: 55), null, note: 42)], seen: 0),
    chat('a', [line(1, ago(days: 1), 'Haha exactly')]),
    chat('c', [line(1, ago(days: 4, hour: 12), 'Your statement is ready.')]),
    chat('d', [line(1, ago(days: 4), 'Lecture link?')]),
    chat('j', [line(1, ago(days: 5), 'Thanks!')]),
  ];
  return StoreData(
    loaded: true,
    online: true,
    me: me,
    people: {for (final person in people) person.accountId: person},
    chats: {for (final chat in chats) chat.id: chat},
    alerts: [Alert(warning())],
  );
}();
