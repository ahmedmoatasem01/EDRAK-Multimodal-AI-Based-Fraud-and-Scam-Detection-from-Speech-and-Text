import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/local/current_call.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/parts.dart';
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

const businessWithSites = Contact(
  accountId: 'bank',
  displayName: 'Horizon Bank',
  savedName: 'My bank',
  verifiedBusiness: true,
  officialDomains: ['horizonbank.example', 'horizon.example'],
  blocked: false,
  conversationId: 'chat-bank',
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
  bool? checked = true,
  String text = '',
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
  text: text,
  checked: checked,
  marks: marks,
  links: links,
);

Decision notCheckedFact(String event) =>
    warning(level: Level.safe, event: event, checked: false);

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

/// The chat of `03_chat_warning.png`. [current] and [facts] bring the warnings.
StoreData chatOfThePicture({
  Decision? current,
  Map<String, Decision> facts = const {},
  bool hidden = false,
  bool blocked = false,
  bool online = true,
  List<ChatLine> more = const [],
}) {
  final chat = Chat(
    'chat-bank',
    accountId: 'bank',
    lines: [
      line(
        1,
        ago(minute: 38),
        'Hello, this is the fraud team at Horizon Bank. '
        'Your card will be frozen today.',
      ),
      line(2, ago(minute: 39), 'Frozen? Why?', mine: true),
      line(3, ago(minute: 40), null, note: 14),
      line(
        4,
        ago(minute: 41),
        'Send me the 6 digit code we just sent you, quickly.',
      ),
      ...more,
    ],
    readUpTo: 2,
    seenUpTo: 9,
    current: current,
    facts: facts,
    hidden: hidden,
  );
  return StoreData(
    loaded: true,
    online: online,
    me: me,
    people: {
      'bank': person('bank', 'Horizon Bank', saved: false, blocked: blocked),
    },
    chats: {chat.id: chat},
  );
}

/// The same chat with its caution, its marks and its warning.
StoreData warnedChat({bool hidden = false, bool blocked = false}) {
  const bankFacts = {
    'object_type': 'OTP',
    'action': 'DISCLOSE_SECRET',
    'claims_to_be': 'Horizon Bank',
    'rule_line': 'No bank needs it.',
  };
  const badges = ['unverified_brand_claim'];
  final now = warning(
    seq: 4,
    event: 'e4',
    facts: bankFacts,
    badges: badges,
    marks: const [Mark(eventId: 'e4', start: 12, end: 24)],
    slots: const [
      Slot(
        slotId: 's1',
        action: RiskyAction.discloseSecret,
        objectType: ObjectType.otp,
        status: 'pending',
        level: Level.warn,
      ),
    ],
    text:
        'This account claims to be Horizon Bank but is not verified; it is asking you to share a one-time code. They '
        'are rushing you. No bank, wallet or friend needs a code, PIN or password that was sent to you.',
  );
  return chatOfThePicture(
    current: now,
    hidden: hidden,
    blocked: blocked,
    facts: {
      'e1': warning(
        level: Level.caution,
        template: 'caution:early_tip',
        facts: const {'claims_to_be': 'Horizon Bank'},
        badges: badges,
      ),
      'e3': warning(
        seq: 3,
        event: 'e3',
        facts: bankFacts,
        badges: badges,
        marks: const [Mark(eventId: 'e3', fromS: 4.5, toS: 8.2)],
      ),
      'e4': now,
    },
  );
}

/// The chat of `06_help_now.png`: the code was shared.
StoreData helpedChat([
  List<HelpItem> items = const [
    HelpItem(action: RiskyAction.discloseSecret, objectType: ObjectType.otp),
  ],
]) => chatOfThePicture(
  current: warning(
    seq: 5,
    event: 'e4',
    level: Level.helpNow,
    template: 'help_now:done_request',
    help: Help(template: 'help_now:steps', items: items),
  ),
);

/// Shield of `07_shield.png`.
StoreData shieldOfThePicture({
  Parts parts = const Parts(
    chats: PartState.on,
    links: PartState.on,
    voiceNotes: PartState.on,
    calls: PartState.on,
  ),
  bool empty = false,
  bool online = true,
}) {
  final prize = person('prize', 'Prize Center', saved: false);
  return chatsOfThePicture.copyWith(
    online: online,
    parts: parts,
    people: {...chatsOfThePicture.people, 'prize': prize},
    chats: {
      ...chatsOfThePicture.chats,
      'chat-prize': const Chat('chat-prize', accountId: 'prize'),
    },
    alerts: [
      if (!empty) ...[
        Alert(warning(at: ago(minute: 41)), seen: true),
        Alert(
          warning(
            at: ago(minute: 38),
            level: Level.caution,
            template: 'caution:early_tip',
            facts: const {'claims_to_be': 'a bank'},
          ),
          seen: true,
        ),
        Alert(
          warning(
            at: ago(days: 1),
            chat: 'chat-prize',
            level: Level.caution,
            template: 'caution:move_channel',
          ),
          seen: true,
        ),
      ],
    ],
  );
}

CallItem call(
  String id,
  DateTime at, {
  bool incoming = true,
  int minutes = 0,
  bool warned = false,
  EndReason end = EndReason.hungUp,
}) => CallItem(
  itemId: 'call-$id',
  callId: 'call-$id-${at.minute}',
  conversationId: 'chat-$id',
  from: incoming ? id : me.accountId,
  startedAt: at,
  durationS: minutes * 60,
  endReason: end,
  warned: warned,
);

/// The call of `04_call.png`: "01:12", and "Protected".
StoreData callOfThePicture({
  CurrentCall Function(CurrentCall call)? change,
  PartState calls = PartState.on,
}) {
  final call = CurrentCall(
    number: 1,
    callId: 'call',
    conversationId: 'chat-bank',
    incoming: true,
    state: CallState.connected,
    checked: true,
    connectedAt: pictureTime.subtract(const Duration(seconds: 72)),
  );
  return warnedChat(hidden: true).copyWith(
    call: () => change == null ? call : change(call),
    parts: Parts(
      chats: PartState.on,
      links: PartState.on,
      voiceNotes: PartState.on,
      calls: calls,
    ),
  );
}

/// The bank sends a link. Null: the server has not said anything about it.
StoreData linkChat(LinkRisk? risk) {
  const text =
      'Confirm your card here: https://horizonbank-verify.example/login';
  final base = chatOfThePicture();
  final chat = base.chats['chat-bank']!;
  final fact = warning(
    level: risk == LinkRisk.high ? Level.warn : Level.safe,
    event: 'e2',
    seq: 2,
    facts: const {
      'object_type': 'CARD',
      'link': {'lookalike_of': 'horizonbank.example', 'domain_age_days': 2},
    },
    links: [
      if (risk != null)
        MessageLink(
          eventId: 'e2',
          start: text.indexOf('https'),
          end: text.length,
          site: 'horizonbank-verify.example',
          risk: risk,
        ),
    ],
  );
  return base.copyWith(
    chats: {
      ...base.chats,
      chat.id: chat.copyWith(
        lines: [chat.lines.first, line(2, ago(minute: 43), text)],
        facts: {if (risk != null) 'e2': fact},
        current: risk == null ? null : fact,
      ),
    },
  );
}

/// The call of `05_call_warning.png`.
StoreData warnedCall({bool hidden = false}) => callOfThePicture(
  change: (call) => call.copyWith(
    warning: warnedChat().chats['chat-bank']!.current,
    hidden: hidden,
    connectedAt: pictureTime.subtract(const Duration(seconds: 84)),
  ),
);

/// The calls of `02c_calls.png`.
final StoreData callsOfThePicture = chatsOfThePicture.copyWith(
  calls: [
    call('bank', ago(minute: 44), minutes: 2, warned: true),
    call('b', ago(minute: 20), incoming: false, minutes: 12),
    call('e', ago(hour: 8, minute: 10), end: EndReason.missed),
    call('a', ago(hour: 8), minutes: 3),
    call('j', ago(hour: 7), incoming: false, minutes: 1),
  ],
);
