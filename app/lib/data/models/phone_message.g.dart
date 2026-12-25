// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'phone_message.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Hello _$HelloFromJson(Map<String, dynamic> json) => Hello(
  token: json['token'] as String,
  deviceId: json['device_id'] as String,
  appVersion: json['app_version'] as String,
  protocol: (json['protocol'] as num).toInt(),
);

Map<String, dynamic> _$HelloToJson(Hello instance) => <String, dynamic>{
  'token': instance.token,
  'device_id': instance.deviceId,
  'app_version': instance.appVersion,
  'protocol': instance.protocol,
};

SendMessage _$SendMessageFromJson(Map<String, dynamic> json) => SendMessage(
  clientId: json['client_id'] as String,
  conversationId: json['conversation_id'] as String,
  text: json['text'] as String,
);

Map<String, dynamic> _$SendMessageToJson(SendMessage instance) =>
    <String, dynamic>{
      'client_id': instance.clientId,
      'conversation_id': instance.conversationId,
      'text': instance.text,
    };

Ack _$AckFromJson(Map<String, dynamic> json) => Ack(
  itemIds: (json['item_ids'] as List<dynamic>).map((e) => e as String).toList(),
);

Map<String, dynamic> _$AckToJson(Ack instance) => <String, dynamic>{
  'item_ids': instance.itemIds,
};

Read _$ReadFromJson(Map<String, dynamic> json) => Read(
  conversationId: json['conversation_id'] as String,
  upToSeq: (json['up_to_seq'] as num).toInt(),
);

Map<String, dynamic> _$ReadToJson(Read instance) => <String, dynamic>{
  'conversation_id': instance.conversationId,
  'up_to_seq': instance.upToSeq,
};

SendTyping _$SendTypingFromJson(Map<String, dynamic> json) => SendTyping(
  conversationId: json['conversation_id'] as String,
  on: json['on'] as bool,
);

Map<String, dynamic> _$SendTypingToJson(SendTyping instance) =>
    <String, dynamic>{
      'conversation_id': instance.conversationId,
      'on': instance.on,
    };

SendFeedback _$SendFeedbackFromJson(Map<String, dynamic> json) => SendFeedback(
  clientId: json['client_id'] as String,
  cardId: json['card_id'] as String,
  revision: (json['revision'] as num).toInt(),
  slotId: json['slot_id'] as String?,
  kind: $enumDecode(_$FeedbackKindEnumMap, json['kind']),
  at: const Seconds().fromJson(json['at'] as num),
);

Map<String, dynamic> _$SendFeedbackToJson(SendFeedback instance) =>
    <String, dynamic>{
      'client_id': instance.clientId,
      'card_id': instance.cardId,
      'revision': instance.revision,
      'slot_id': instance.slotId,
      'kind': _$FeedbackKindEnumMap[instance.kind]!,
      'at': const Seconds().toJson(instance.at),
    };

const _$FeedbackKindEnumMap = {
  FeedbackKind.dismiss: 'dismiss',
  FeedbackKind.reportMissedScam: 'report_missed_scam',
  FeedbackKind.markFalseAlarm: 'mark_false_alarm',
  FeedbackKind.alreadyDidIt: 'already_did_it',
  FeedbackKind.blockContact: 'block_contact',
  FeedbackKind.displayed: 'displayed',
};
