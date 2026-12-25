// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'parts.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Parts _$PartsFromJson(Map<String, dynamic> json) => Parts(
  chats:
      $enumDecodeNullable(
        _$PartStateEnumMap,
        json['chats'],
        unknownValue: PartState.off,
      ) ??
      PartState.off,
  links:
      $enumDecodeNullable(
        _$PartStateEnumMap,
        json['links'],
        unknownValue: PartState.off,
      ) ??
      PartState.off,
  voiceNotes:
      $enumDecodeNullable(
        _$PartStateEnumMap,
        json['voice_notes'],
        unknownValue: PartState.off,
      ) ??
      PartState.off,
  calls:
      $enumDecodeNullable(
        _$PartStateEnumMap,
        json['calls'],
        unknownValue: PartState.off,
      ) ??
      PartState.off,
);

Map<String, dynamic> _$PartsToJson(Parts instance) => <String, dynamic>{
  'chats': _$PartStateEnumMap[instance.chats]!,
  'links': _$PartStateEnumMap[instance.links]!,
  'voice_notes': _$PartStateEnumMap[instance.voiceNotes]!,
  'calls': _$PartStateEnumMap[instance.calls]!,
};

const _$PartStateEnumMap = {
  PartState.on: 'on',
  PartState.basic: 'basic',
  PartState.off: 'off',
};
