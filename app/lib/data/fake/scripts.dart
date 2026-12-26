import 'dart:convert';

import 'package:edrak/data/fake/golden_conversations.dart';
import 'package:edrak/data/models/parts.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/values.dart';

const _allOn = Parts(
  chats: PartState.on,
  links: PartState.on,
  voiceNotes: PartState.on,
  calls: PartState.on,
);

/// What the fake back end can play. The conversations come from the golden set.
enum Script {
  normalChat('Normal chat', ['G05']),
  bankScamChat('Bank scam in a chat', ['G01']),
  bankScamCall('Bank scam in a call', ['G02']),
  friendMoney('Friend asks for money', ['G18']),
  lookAlikeLink('Look-alike link', ['G06']),
  arabic('Arabic message', ['G07']),

  /// The connection breaks twice: once before my message, once before theirs.
  offline(
    'Offline',
    ['G04'],
    breaks: {0: Duration(seconds: 12), 1: Duration(seconds: 8)},
  ),

  /// Every answer takes seconds, and the facts about the link come late.
  slow(
    'Slow',
    ['G26'],
    answer: Duration(seconds: 3),
    decision: Duration(seconds: 6),
  ),
  empty('Empty', []),

  /// Voice notes and calls are not checked, and chats stop being checked for a while.
  notChecking(
    'A part is not checking',
    ['G15', 'G10'],
    parts: Parts(
      chats: PartState.on,
      links: PartState.on,
      voiceNotes: PartState.off,
      calls: PartState.off,
    ),
    chatsOffAt: 3,
  );

  const Script(
    this.label,
    this.conversations, {
    this.parts = _allOn,
    this.answer = const Duration(milliseconds: 150),
    this.decision = const Duration(milliseconds: 600),
    this.breaks = const {},
    this.chatsOffAt,
  });

  /// Only for the dev menu.
  final String label;
  final List<String> conversations;
  final Parts parts;

  /// How long a request takes, and how long a decision comes after its message.
  final Duration answer;
  final Duration decision;

  /// After the step with this number the connection breaks for this long.
  final Map<int, Duration> breaks;

  /// During this step of the first conversation the chat checks are off. Its decision comes when they are back.
  final int? chatsOffAt;

  /// Two old messages of a verified company, so the lists are not bare.
  List<String> get history => this == empty ? const [] : const ['G12'];
}

/// One golden conversation, as `tools/make_fixtures.py` wrote it.
class GoldenConversation {
  GoldenConversation._(Map<String, dynamic> json)
    : id = json['conversation_id'] as String,
      person = Contact.fromJson(json['person'] as Map<String, dynamic>),
      steps = [
        for (final step in json['steps'] as List)
          GoldenStep(step as Map<String, dynamic>),
      ];

  static final Map<String, dynamic> _all =
      jsonDecode(goldenConversations) as Map<String, dynamic>;

  /// [name] is the number in the golden set, for example `G01`.
  factory GoldenConversation(String name) =>
      GoldenConversation._(_all[name] as Map<String, dynamic>);

  final String id;
  final Contact person;
  final List<GoldenStep> steps;
}

extension type GoldenStep(Map<String, dynamic> json) {
  double get atSeconds => (json['t_s'] as num).toDouble();
  bool get mine => json['mine'] as bool;
  String get channel => json['channel'] as String;
  String get eventId => json['event_id'] as String;

  /// New facts about an older message, not a new message.
  bool get late => json['late'] as bool;
  String? get text => json['text'] as String?;
  Map<String, dynamic>? get note => json['note'] as Map<String, dynamic>?;
  Map<String, dynamic> get decision => json['decision'] as Map<String, dynamic>;

  /// For each open request: what the rules decide after "I already did it".
  Map<String, dynamic> get done => json['done'] as Map<String, dynamic>;
}
