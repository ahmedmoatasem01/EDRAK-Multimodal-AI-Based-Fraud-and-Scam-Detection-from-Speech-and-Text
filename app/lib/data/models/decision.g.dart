// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'decision.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Decision _$DecisionFromJson(Map<String, dynamic> json) => Decision(
  conversationId: json['conversation_id'] as String,
  eventId: json['event_id'] as String,
  cardId: json['card_id'] as String,
  revision: (json['revision'] as num).toInt(),
  decisionSeq: (json['decision_seq'] as num).toInt(),
  decidedAt: const Seconds().fromJson(json['decided_at'] as num),
  level: $enumDecode(_$LevelEnumMap, json['level']),
  reason: json['reason'] == null
      ? null
      : Reason.fromJson(json['reason'] as Map<String, dynamic>),
  help: json['help'] == null
      ? null
      : Help.fromJson(json['help'] as Map<String, dynamic>),
  ui: DecisionUi.fromJson(json['ui'] as Map<String, dynamic>),
  slots: (json['slots'] as List<dynamic>)
      .map((e) => Slot.fromJson(e as Map<String, dynamic>))
      .toList(),
  text: json['text'] as String,
  noteId: json['note_id'] as String?,
  part: (json['part'] as num?)?.toInt(),
  checked: json['checked'] as bool?,
  links: (json['links'] as List<dynamic>?)
      ?.map((e) => MessageLink.fromJson(e as Map<String, dynamic>))
      .toList(),
  marks: (json['marks'] as List<dynamic>?)
      ?.map((e) => Mark.fromJson(e as Map<String, dynamic>))
      .toList(),
  rules: (json['rules'] as List<dynamic>?)?.map((e) => e as String).toList(),
);

Map<String, dynamic> _$DecisionToJson(Decision instance) => <String, dynamic>{
  'conversation_id': instance.conversationId,
  'event_id': instance.eventId,
  'card_id': instance.cardId,
  'revision': instance.revision,
  'decision_seq': instance.decisionSeq,
  'decided_at': const Seconds().toJson(instance.decidedAt),
  'level': _$LevelEnumMap[instance.level]!,
  'reason': instance.reason?.toJson(),
  'help': instance.help?.toJson(),
  'ui': instance.ui.toJson(),
  'slots': instance.slots.map((e) => e.toJson()).toList(),
  'text': instance.text,
  'note_id': ?instance.noteId,
  'part': ?instance.part,
  'checked': ?instance.checked,
  'links': ?instance.links?.map((e) => e.toJson()).toList(),
  'marks': ?instance.marks?.map((e) => e.toJson()).toList(),
  'rules': ?instance.rules,
};

const _$LevelEnumMap = {
  Level.safe: 'SAFE',
  Level.caution: 'CAUTION',
  Level.warn: 'WARN',
  Level.helpNow: 'HELP_NOW',
};

Reason _$ReasonFromJson(Map<String, dynamic> json) => Reason(
  template: json['template'] as String,
  facts: json['facts'] as Map<String, dynamic>,
);

Map<String, dynamic> _$ReasonToJson(Reason instance) => <String, dynamic>{
  'template': instance.template,
  'facts': instance.facts,
};

Help _$HelpFromJson(Map<String, dynamic> json) => Help(
  template: json['template'] as String,
  items: (json['items'] as List<dynamic>)
      .map((e) => HelpItem.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$HelpToJson(Help instance) => <String, dynamic>{
  'template': instance.template,
  'items': instance.items.map((e) => e.toJson()).toList(),
};

HelpItem _$HelpItemFromJson(Map<String, dynamic> json) => HelpItem(
  action: $enumDecodeNullable(
    _$RiskyActionEnumMap,
    json['action'],
    unknownValue: JsonKey.nullForUndefinedEnumValue,
  ),
  objectType: $enumDecodeNullable(
    _$ObjectTypeEnumMap,
    json['object_type'],
    unknownValue: ObjectType.other,
  ),
);

Map<String, dynamic> _$HelpItemToJson(HelpItem instance) => <String, dynamic>{
  'action': _$RiskyActionEnumMap[instance.action],
  'object_type': _$ObjectTypeEnumMap[instance.objectType],
};

const _$RiskyActionEnumMap = {
  RiskyAction.transferValue: 'TRANSFER_VALUE',
  RiskyAction.discloseSecret: 'DISCLOSE_SECRET',
  RiskyAction.grantAccess: 'GRANT_ACCESS',
  RiskyAction.openOrExecute: 'OPEN_OR_EXECUTE',
  RiskyAction.changeSecuritySetting: 'CHANGE_SECURITY_SETTING',
  RiskyAction.bypassVerification: 'BYPASS_VERIFICATION',
  RiskyAction.moveChannel: 'MOVE_CHANNEL',
  RiskyAction.receiveOrForwardFunds: 'RECEIVE_OR_FORWARD_FUNDS',
  RiskyAction.sendMedia: 'SEND_MEDIA',
};

const _$ObjectTypeEnumMap = {
  ObjectType.money: 'MONEY',
  ObjectType.otp: 'OTP',
  ObjectType.pin: 'PIN',
  ObjectType.password: 'PASSWORD',
  ObjectType.card: 'CARD',
  ObjectType.accountLogin: 'ACCOUNT_LOGIN',
  ObjectType.accessId: 'ACCESS_ID',
  ObjectType.remoteAccess: 'REMOTE_ACCESS',
  ObjectType.app: 'APP',
  ObjectType.link: 'LINK',
  ObjectType.nationalId: 'NATIONAL_ID',
  ObjectType.photos: 'PHOTOS',
  ObjectType.iban: 'IBAN',
  ObjectType.channel: 'CHANNEL',
  ObjectType.setting: 'SETTING',
  ObjectType.verification: 'VERIFICATION',
  ObjectType.other: 'OTHER',
};

DecisionUi _$DecisionUiFromJson(Map<String, dynamic> json) => DecisionUi(
  sound: json['sound'] as bool,
  vibrate: json['vibrate'] as bool,
  fullScreen: json['full_screen'] as bool,
  protectionNotice: json['protection_notice'] as bool,
  badges: (json['badges'] as List<dynamic>).map((e) => e as String).toList(),
  showToOtherParty: json['show_to_other_party'] as bool,
);

Map<String, dynamic> _$DecisionUiToJson(DecisionUi instance) =>
    <String, dynamic>{
      'sound': instance.sound,
      'vibrate': instance.vibrate,
      'full_screen': instance.fullScreen,
      'protection_notice': instance.protectionNotice,
      'badges': instance.badges,
      'show_to_other_party': instance.showToOtherParty,
    };

Slot _$SlotFromJson(Map<String, dynamic> json) => Slot(
  slotId: json['slot_id'] as String,
  action: $enumDecodeNullable(
    _$RiskyActionEnumMap,
    json['action'],
    unknownValue: JsonKey.nullForUndefinedEnumValue,
  ),
  objectType: $enumDecodeNullable(
    _$ObjectTypeEnumMap,
    json['object_type'],
    unknownValue: ObjectType.other,
  ),
  status: json['status'] as String,
  level: $enumDecode(_$LevelEnumMap, json['level']),
);

Map<String, dynamic> _$SlotToJson(Slot instance) => <String, dynamic>{
  'slot_id': instance.slotId,
  'action': _$RiskyActionEnumMap[instance.action],
  'object_type': _$ObjectTypeEnumMap[instance.objectType],
  'status': instance.status,
  'level': _$LevelEnumMap[instance.level]!,
};

MessageLink _$MessageLinkFromJson(Map<String, dynamic> json) => MessageLink(
  eventId: json['event_id'] as String,
  start: (json['start'] as num).toInt(),
  end: (json['end'] as num).toInt(),
  site: json['site'] as String,
  risk: $enumDecode(
    _$LinkRiskEnumMap,
    json['risk'],
    unknownValue: LinkRisk.high,
  ),
);

Map<String, dynamic> _$MessageLinkToJson(MessageLink instance) =>
    <String, dynamic>{
      'event_id': instance.eventId,
      'start': instance.start,
      'end': instance.end,
      'site': instance.site,
      'risk': _$LinkRiskEnumMap[instance.risk]!,
    };

const _$LinkRiskEnumMap = {
  LinkRisk.low: 'low',
  LinkRisk.medium: 'medium',
  LinkRisk.high: 'high',
};

Mark _$MarkFromJson(Map<String, dynamic> json) => Mark(
  eventId: json['event_id'] as String,
  start: (json['start'] as num?)?.toInt(),
  end: (json['end'] as num?)?.toInt(),
  fromS: (json['from_s'] as num?)?.toDouble(),
  toS: (json['to_s'] as num?)?.toDouble(),
);

Map<String, dynamic> _$MarkToJson(Mark instance) => <String, dynamic>{
  'event_id': instance.eventId,
  'start': ?instance.start,
  'end': ?instance.end,
  'from_s': ?instance.fromS,
  'to_s': ?instance.toS,
};
