import 'package:json_annotation/json_annotation.dart';

import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/parts.dart';
import 'package:edrak/data/models/values.dart';

part 'server_message.g.dart';

/// Everything the server sends over the WebSocket.
sealed class ServerMessage {
  const ServerMessage();

  /// Null when this app does not know the type: a newer server may send more, and the phone ignores it.
  static ServerMessage? parse(Map<String, dynamic> json) =>
      switch (json['type']) {
        Ready.type => _$ReadyFromJson(json),
        Accepted.type => _$AcceptedFromJson(json),
        Rejected.type => _$RejectedFromJson(json),
        ServerItem.type => ServerItem.fromJson(json),
        ChatStatus.type => _$ChatStatusFromJson(json),
        Typing.type => _$TypingFromJson(json),
        CallUpdate.type => _$CallUpdateFromJson(json),
        FeedbackSaved.type => _$FeedbackSavedFromJson(json),
        PartsChanged.type => _$PartsChangedFromJson(json),
        SignedOut.type => _$SignedOutFromJson(json),
        Pong.type => const Pong(),
        ServerError.type => _$ServerErrorFromJson(json),
        _ => null,
      };

  Map<String, dynamic> toJson();
}

@Seconds()
@JsonSerializable()
class Ready extends ServerMessage {
  const Ready({required this.accountId, required this.serverTime});

  static const type = 'ready';

  final String accountId;
  final DateTime serverTime;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$ReadyToJson(this)};
}

@Seconds()
@JsonSerializable()
class Accepted extends ServerMessage {
  const Accepted({
    required this.clientId,
    required this.eventId,
    required this.seq,
    required this.at,
  });

  static const type = 'accepted';

  final String clientId;
  final String eventId;
  final int seq;
  final DateTime at;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$AcceptedToJson(this)};
}

@JsonSerializable()
class Rejected extends ServerMessage {
  const Rejected({required this.clientId, required this.code});

  static const type = 'rejected';

  final String clientId;
  @JsonKey(unknownEnumValue: RejectCode.badRequest)
  final RejectCode code;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$RejectedToJson(this)};
}

/// Something the server keeps until the phone saved it and sent an `ack` with [itemId].
sealed class ServerItem extends ServerMessage {
  const ServerItem({required this.itemId});

  factory ServerItem.fromJson(Map<String, dynamic> json) =>
      switch (json['kind']) {
        MessageItem.kind => _$MessageItemFromJson(json),
        DecisionItem.kind => DecisionItem(
          itemId: json['item_id'] as String,
          decision: Decision.fromJson(json),
        ),
        CallItem.kind => _$CallItemFromJson(json),
        ContactGoneItem.kind => _$ContactGoneItemFromJson(json),
        _ => UnknownItem(itemId: json['item_id'] as String),
      };

  static const type = 'item';

  final String itemId;
}

/// A text message has [text], a voice note has [note].
@Seconds()
@JsonSerializable()
class MessageItem extends ServerItem {
  const MessageItem({
    required super.itemId,
    required this.eventId,
    required this.conversationId,
    required this.seq,
    required this.from,
    required this.channel,
    required this.sentAt,
    this.text,
    this.note,
  });

  static const kind = 'message';

  final String eventId;
  final String conversationId;
  final int seq;
  final String from;
  final MessageChannel channel;
  final DateTime sentAt;
  @JsonKey(includeIfNull: false)
  final String? text;
  @JsonKey(includeIfNull: false)
  final VoiceNote? note;

  @override
  Map<String, dynamic> toJson() => {
    'type': ServerItem.type,
    'kind': kind,
    ..._$MessageItemToJson(this),
  };
}

@JsonSerializable()
class VoiceNote {
  const VoiceNote({required this.noteId, required this.durationS});

  factory VoiceNote.fromJson(Map<String, dynamic> json) =>
      _$VoiceNoteFromJson(json);

  final String noteId;
  final double durationS;

  Map<String, dynamic> toJson() => _$VoiceNoteToJson(this);
}

class DecisionItem extends ServerItem {
  const DecisionItem({required super.itemId, required this.decision});

  static const kind = 'decision';

  final Decision decision;

  @override
  Map<String, dynamic> toJson() => {
    'type': ServerItem.type,
    'kind': kind,
    'item_id': itemId,
    ...decision.toJson(),
  };
}

/// One finished call, for the list of calls.
@Seconds()
@JsonSerializable()
class CallItem extends ServerItem {
  const CallItem({
    required super.itemId,
    required this.callId,
    required this.conversationId,
    required this.from,
    required this.startedAt,
    required this.durationS,
    required this.endReason,
    required this.warned,
  });

  static const kind = 'call';

  final String callId;
  final String conversationId;
  final String from;
  final DateTime startedAt;
  final double durationS;
  @JsonKey(unknownEnumValue: EndReason.failed)
  final EndReason endReason;
  final bool warned;

  @override
  Map<String, dynamic> toJson() => {
    'type': ServerItem.type,
    'kind': kind,
    ..._$CallItemToJson(this),
  };
}

@JsonSerializable()
class ContactGoneItem extends ServerItem {
  const ContactGoneItem({required super.itemId, required this.accountId});

  static const kind = 'contact.gone';

  final String accountId;

  @override
  Map<String, dynamic> toJson() => {
    'type': ServerItem.type,
    'kind': kind,
    ..._$ContactGoneItemToJson(this),
  };
}

/// An item this app does not know. It shows nothing, but it is acknowledged, or the server would send it for ever.
class UnknownItem extends ServerItem {
  const UnknownItem({required super.itemId});

  @override
  Map<String, dynamic> toJson() => {'type': ServerItem.type, 'item_id': itemId};
}

/// How far the other person got and read the messages of a chat.
@JsonSerializable()
class ChatStatus extends ServerMessage {
  const ChatStatus({
    required this.conversationId,
    required this.deliveredUpTo,
    required this.readUpTo,
  });

  static const type = 'status';

  final String conversationId;
  final int deliveredUpTo;
  final int readUpTo;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$ChatStatusToJson(this)};
}

@JsonSerializable()
class Typing extends ServerMessage {
  const Typing({required this.conversationId, required this.on});

  static const type = 'typing';

  final String conversationId;
  final bool on;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$TypingToJson(this)};
}

@JsonSerializable()
class CallUpdate extends ServerMessage {
  const CallUpdate({
    required this.callId,
    required this.conversationId,
    required this.state,
    required this.checked,
    this.endReason,
  });

  static const type = 'call';

  final String callId;
  final String conversationId;
  final CallState state;

  /// True only while the call is really being checked (rule R10).
  final bool checked;
  @JsonKey(includeIfNull: false, unknownEnumValue: EndReason.failed)
  final EndReason? endReason;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$CallUpdateToJson(this)};
}

@JsonSerializable()
class FeedbackSaved extends ServerMessage {
  const FeedbackSaved({required this.clientId});

  static const type = 'feedback.saved';

  final String clientId;

  @override
  Map<String, dynamic> toJson() => {
    'type': type,
    ..._$FeedbackSavedToJson(this),
  };
}

@JsonSerializable()
class PartsChanged extends ServerMessage {
  const PartsChanged({required this.parts});

  static const type = 'parts';

  final Parts parts;

  @override
  Map<String, dynamic> toJson() => {
    'type': type,
    ..._$PartsChangedToJson(this),
  };
}

@JsonSerializable()
class SignedOut extends ServerMessage {
  const SignedOut({required this.why});

  static const type = 'signed_out';

  @JsonKey(unknownEnumValue: SignedOutWhy.expired)
  final SignedOutWhy why;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$SignedOutToJson(this)};
}

class Pong extends ServerMessage {
  const Pong();

  static const type = 'pong';

  @override
  Map<String, dynamic> toJson() => {'type': type};
}

@JsonSerializable()
class ServerError extends ServerMessage {
  const ServerError({required this.error});

  static const type = 'error';

  final ErrorDetail error;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$ServerErrorToJson(this)};
}

/// The same shape in a REST answer and in the WebSocket message `error`.
@JsonSerializable()
class ErrorDetail {
  const ErrorDetail({required this.code, required this.retryAfterS});

  factory ErrorDetail.fromJson(Map<String, dynamic> json) =>
      _$ErrorDetailFromJson(json);

  final String code;
  final double retryAfterS;

  Map<String, dynamic> toJson() => _$ErrorDetailToJson(this);
}
