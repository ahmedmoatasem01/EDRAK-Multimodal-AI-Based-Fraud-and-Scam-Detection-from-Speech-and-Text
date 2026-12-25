import 'package:json_annotation/json_annotation.dart';

import 'package:edrak/data/models/values.dart';

part 'decision.g.dart';

/// What the server decided for this person about one message, or about a chat after time or feedback.
@Seconds()
@JsonSerializable()
class Decision {
  const Decision({
    required this.conversationId,
    required this.eventId,
    required this.cardId,
    required this.revision,
    required this.decisionSeq,
    required this.decidedAt,
    required this.level,
    required this.reason,
    required this.help,
    required this.ui,
    required this.slots,
    required this.text,
    this.noteId,
    this.part,
    this.checked,
    this.links,
    this.marks,
    this.rules,
  });

  factory Decision.fromJson(Map<String, dynamic> json) =>
      _$DecisionFromJson(json);

  final String conversationId;
  final String eventId;
  final String cardId;
  final int revision;

  /// The decision with the highest number gives the level, reason, help and requests of the chat.
  final int decisionSeq;
  final DateTime decidedAt;
  final Level level;
  final Reason? reason;
  final Help? help;
  final DecisionUi ui;
  final List<Slot> slots;

  /// The full sentence for the details sheet. The only text that comes from the server.
  final String text;

  /// Only for a voice note.
  @JsonKey(includeIfNull: false)
  final String? noteId;
  @JsonKey(includeIfNull: false)
  final int? part;

  /// These three belong to the message [eventId]. All are null when the decision was made by time or by feedback:
  /// then what the phone knows about the message stays as it is.
  @JsonKey(includeIfNull: false)
  final bool? checked;
  @JsonKey(includeIfNull: false)
  final List<MessageLink>? links;
  @JsonKey(includeIfNull: false)
  final List<Mark>? marks;

  /// Only while the server runs for development.
  @JsonKey(includeIfNull: false)
  final List<String>? rules;

  Map<String, dynamic> toJson() => _$DecisionToJson(this);
}

/// Which text to show (Appendix E) and the facts that go into it.
@JsonSerializable()
class Reason {
  const Reason({required this.template, required this.facts});

  factory Reason.fromJson(Map<String, dynamic> json) => _$ReasonFromJson(json);

  final String template;
  final Map<String, dynamic> facts;

  Map<String, dynamic> toJson() => _$ReasonToJson(this);
}

/// What to do now, most urgent first.
@JsonSerializable()
class Help {
  const Help({required this.template, required this.items});

  factory Help.fromJson(Map<String, dynamic> json) => _$HelpFromJson(json);

  final String template;
  final List<HelpItem> items;

  Map<String, dynamic> toJson() => _$HelpToJson(this);
}

@JsonSerializable()
class HelpItem {
  const HelpItem({required this.action, required this.objectType});

  factory HelpItem.fromJson(Map<String, dynamic> json) =>
      _$HelpItemFromJson(json);

  @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
  final RiskyAction? action;
  @JsonKey(unknownEnumValue: ObjectType.other)
  final ObjectType? objectType;

  Map<String, dynamic> toJson() => _$HelpItemToJson(this);
}

/// How the warning may announce itself. `showToOtherParty` is always false: warnings go only to the protected person.
@JsonSerializable()
class DecisionUi {
  const DecisionUi({
    required this.sound,
    required this.vibrate,
    required this.fullScreen,
    required this.protectionNotice,
    required this.badges,
    required this.showToOtherParty,
  });

  factory DecisionUi.fromJson(Map<String, dynamic> json) =>
      _$DecisionUiFromJson(json);

  final bool sound;
  final bool vibrate;
  final bool fullScreen;
  final bool protectionNotice;
  final List<String> badges;
  final bool showToOtherParty;

  Map<String, dynamic> toJson() => _$DecisionUiToJson(this);
}

/// One request of the other person, for example "send the code".
@JsonSerializable()
class Slot {
  const Slot({
    required this.slotId,
    required this.action,
    required this.objectType,
    required this.status,
    required this.level,
  });

  factory Slot.fromJson(Map<String, dynamic> json) => _$SlotFromJson(json);

  final String slotId;
  @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
  final RiskyAction? action;
  @JsonKey(unknownEnumValue: ObjectType.other)
  final ObjectType? objectType;
  final String status;
  final Level level;

  Map<String, dynamic> toJson() => _$SlotToJson(this);
}

/// A link in a message. [start] and [end] count as Dart strings do, in UTF-16 units.
@JsonSerializable()
class MessageLink {
  const MessageLink({
    required this.eventId,
    required this.start,
    required this.end,
    required this.site,
    required this.risk,
  });

  factory MessageLink.fromJson(Map<String, dynamic> json) =>
      _$MessageLinkFromJson(json);

  final String eventId;
  final int start;
  final int end;
  final String site;

  /// "Open" is missing when the risk is high, so an unknown risk counts as high.
  @JsonKey(unknownEnumValue: LinkRisk.high)
  final LinkRisk risk;

  Map<String, dynamic> toJson() => _$MessageLinkToJson(this);
}

/// Marked words: a place in a text, or a time in a voice note.
@JsonSerializable(includeIfNull: false)
class Mark {
  const Mark({
    required this.eventId,
    this.start,
    this.end,
    this.fromS,
    this.toS,
  });

  factory Mark.fromJson(Map<String, dynamic> json) => _$MarkFromJson(json);

  final String eventId;
  final int? start;
  final int? end;
  final double? fromS;
  final double? toS;

  Map<String, dynamic> toJson() => _$MarkToJson(this);
}
