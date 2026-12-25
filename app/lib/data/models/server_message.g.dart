// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'server_message.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Ready _$ReadyFromJson(Map<String, dynamic> json) => Ready(
  accountId: json['account_id'] as String,
  serverTime: const Seconds().fromJson(json['server_time'] as num),
);

Map<String, dynamic> _$ReadyToJson(Ready instance) => <String, dynamic>{
  'account_id': instance.accountId,
  'server_time': const Seconds().toJson(instance.serverTime),
};

Accepted _$AcceptedFromJson(Map<String, dynamic> json) => Accepted(
  clientId: json['client_id'] as String,
  eventId: json['event_id'] as String,
  seq: (json['seq'] as num).toInt(),
  at: const Seconds().fromJson(json['at'] as num),
);

Map<String, dynamic> _$AcceptedToJson(Accepted instance) => <String, dynamic>{
  'client_id': instance.clientId,
  'event_id': instance.eventId,
  'seq': instance.seq,
  'at': const Seconds().toJson(instance.at),
};

Rejected _$RejectedFromJson(Map<String, dynamic> json) => Rejected(
  clientId: json['client_id'] as String,
  code: $enumDecode(
    _$RejectCodeEnumMap,
    json['code'],
    unknownValue: RejectCode.badRequest,
  ),
);

Map<String, dynamic> _$RejectedToJson(Rejected instance) => <String, dynamic>{
  'client_id': instance.clientId,
  'code': _$RejectCodeEnumMap[instance.code]!,
};

const _$RejectCodeEnumMap = {
  RejectCode.tooLong: 'too_long',
  RejectCode.notYourChat: 'not_your_chat',
  RejectCode.accountGone: 'account_gone',
  RejectCode.suspended: 'suspended',
  RejectCode.slowDown: 'slow_down',
  RejectCode.badRequest: 'bad_request',
};

MessageItem _$MessageItemFromJson(Map<String, dynamic> json) => MessageItem(
  itemId: json['item_id'] as String,
  eventId: json['event_id'] as String,
  conversationId: json['conversation_id'] as String,
  seq: (json['seq'] as num).toInt(),
  from: json['from'] as String,
  channel: $enumDecode(_$MessageChannelEnumMap, json['channel']),
  sentAt: const Seconds().fromJson(json['sent_at'] as num),
  text: json['text'] as String?,
  note: json['note'] == null
      ? null
      : VoiceNote.fromJson(json['note'] as Map<String, dynamic>),
);

Map<String, dynamic> _$MessageItemToJson(MessageItem instance) =>
    <String, dynamic>{
      'item_id': instance.itemId,
      'event_id': instance.eventId,
      'conversation_id': instance.conversationId,
      'seq': instance.seq,
      'from': instance.from,
      'channel': _$MessageChannelEnumMap[instance.channel]!,
      'sent_at': const Seconds().toJson(instance.sentAt),
      'text': ?instance.text,
      'note': ?instance.note?.toJson(),
    };

const _$MessageChannelEnumMap = {
  MessageChannel.chat: 'chat',
  MessageChannel.voiceNote: 'voice_note',
};

VoiceNote _$VoiceNoteFromJson(Map<String, dynamic> json) => VoiceNote(
  noteId: json['note_id'] as String,
  durationS: (json['duration_s'] as num).toDouble(),
);

Map<String, dynamic> _$VoiceNoteToJson(VoiceNote instance) => <String, dynamic>{
  'note_id': instance.noteId,
  'duration_s': instance.durationS,
};

CallItem _$CallItemFromJson(Map<String, dynamic> json) => CallItem(
  itemId: json['item_id'] as String,
  callId: json['call_id'] as String,
  conversationId: json['conversation_id'] as String,
  from: json['from'] as String,
  startedAt: const Seconds().fromJson(json['started_at'] as num),
  durationS: (json['duration_s'] as num).toDouble(),
  endReason: $enumDecode(
    _$EndReasonEnumMap,
    json['end_reason'],
    unknownValue: EndReason.failed,
  ),
  warned: json['warned'] as bool,
);

Map<String, dynamic> _$CallItemToJson(CallItem instance) => <String, dynamic>{
  'item_id': instance.itemId,
  'call_id': instance.callId,
  'conversation_id': instance.conversationId,
  'from': instance.from,
  'started_at': const Seconds().toJson(instance.startedAt),
  'duration_s': instance.durationS,
  'end_reason': _$EndReasonEnumMap[instance.endReason]!,
  'warned': instance.warned,
};

const _$EndReasonEnumMap = {
  EndReason.hungUp: 'hung_up',
  EndReason.declined: 'declined',
  EndReason.noticeDeclined: 'notice_declined',
  EndReason.missed: 'missed',
  EndReason.busy: 'busy',
  EndReason.cancelled: 'cancelled',
  EndReason.failed: 'failed',
};

ContactGoneItem _$ContactGoneItemFromJson(Map<String, dynamic> json) =>
    ContactGoneItem(
      itemId: json['item_id'] as String,
      accountId: json['account_id'] as String,
    );

Map<String, dynamic> _$ContactGoneItemToJson(ContactGoneItem instance) =>
    <String, dynamic>{
      'item_id': instance.itemId,
      'account_id': instance.accountId,
    };

ChatStatus _$ChatStatusFromJson(Map<String, dynamic> json) => ChatStatus(
  conversationId: json['conversation_id'] as String,
  deliveredUpTo: (json['delivered_up_to'] as num).toInt(),
  readUpTo: (json['read_up_to'] as num).toInt(),
);

Map<String, dynamic> _$ChatStatusToJson(ChatStatus instance) =>
    <String, dynamic>{
      'conversation_id': instance.conversationId,
      'delivered_up_to': instance.deliveredUpTo,
      'read_up_to': instance.readUpTo,
    };

Typing _$TypingFromJson(Map<String, dynamic> json) => Typing(
  conversationId: json['conversation_id'] as String,
  on: json['on'] as bool,
);

Map<String, dynamic> _$TypingToJson(Typing instance) => <String, dynamic>{
  'conversation_id': instance.conversationId,
  'on': instance.on,
};

CallUpdate _$CallUpdateFromJson(Map<String, dynamic> json) => CallUpdate(
  callId: json['call_id'] as String,
  conversationId: json['conversation_id'] as String,
  state: $enumDecode(_$CallStateEnumMap, json['state']),
  checked: json['checked'] as bool,
  endReason: $enumDecodeNullable(
    _$EndReasonEnumMap,
    json['end_reason'],
    unknownValue: EndReason.failed,
  ),
);

Map<String, dynamic> _$CallUpdateToJson(CallUpdate instance) =>
    <String, dynamic>{
      'call_id': instance.callId,
      'conversation_id': instance.conversationId,
      'state': _$CallStateEnumMap[instance.state]!,
      'checked': instance.checked,
      'end_reason': ?_$EndReasonEnumMap[instance.endReason],
    };

const _$CallStateEnumMap = {
  CallState.ringing: 'ringing',
  CallState.answered: 'answered',
  CallState.connecting: 'connecting',
  CallState.connected: 'connected',
  CallState.ended: 'ended',
};

FeedbackSaved _$FeedbackSavedFromJson(Map<String, dynamic> json) =>
    FeedbackSaved(clientId: json['client_id'] as String);

Map<String, dynamic> _$FeedbackSavedToJson(FeedbackSaved instance) =>
    <String, dynamic>{'client_id': instance.clientId};

PartsChanged _$PartsChangedFromJson(Map<String, dynamic> json) =>
    PartsChanged(parts: Parts.fromJson(json['parts'] as Map<String, dynamic>));

Map<String, dynamic> _$PartsChangedToJson(PartsChanged instance) =>
    <String, dynamic>{'parts': instance.parts.toJson()};

SignedOut _$SignedOutFromJson(Map<String, dynamic> json) => SignedOut(
  why: $enumDecode(
    _$SignedOutWhyEnumMap,
    json['why'],
    unknownValue: SignedOutWhy.expired,
  ),
);

Map<String, dynamic> _$SignedOutToJson(SignedOut instance) => <String, dynamic>{
  'why': _$SignedOutWhyEnumMap[instance.why]!,
};

const _$SignedOutWhyEnumMap = {
  SignedOutWhy.otherPhone: 'other_phone',
  SignedOutWhy.suspended: 'suspended',
  SignedOutWhy.deleted: 'deleted',
  SignedOutWhy.expired: 'expired',
};

ServerError _$ServerErrorFromJson(Map<String, dynamic> json) => ServerError(
  error: ErrorDetail.fromJson(json['error'] as Map<String, dynamic>),
);

Map<String, dynamic> _$ServerErrorToJson(ServerError instance) =>
    <String, dynamic>{'error': instance.error.toJson()};

ErrorDetail _$ErrorDetailFromJson(Map<String, dynamic> json) => ErrorDetail(
  code: json['code'] as String,
  retryAfterS: (json['retry_after_s'] as num).toDouble(),
);

Map<String, dynamic> _$ErrorDetailToJson(ErrorDetail instance) =>
    <String, dynamic>{
      'code': instance.code,
      'retry_after_s': instance.retryAfterS,
    };
