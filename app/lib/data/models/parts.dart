import 'package:json_annotation/json_annotation.dart';

import 'package:edrak/data/models/values.dart';

part 'parts.g.dart';

/// Which parts are checking right now (rule R10). What the server does not say, or says in a way this app does not
/// know, counts as off.
@JsonSerializable()
class Parts {
  const Parts({
    this.chats = PartState.off,
    this.links = PartState.off,
    this.voiceNotes = PartState.off,
    this.calls = PartState.off,
  });

  factory Parts.fromJson(Map<String, dynamic> json) => _$PartsFromJson(json);

  @JsonKey(unknownEnumValue: PartState.off)
  final PartState chats;
  @JsonKey(unknownEnumValue: PartState.off)
  final PartState links;
  @JsonKey(unknownEnumValue: PartState.off)
  final PartState voiceNotes;
  @JsonKey(unknownEnumValue: PartState.off)
  final PartState calls;

  Map<String, dynamic> toJson() => _$PartsToJson(this);
}
