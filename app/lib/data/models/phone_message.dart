import 'package:json_annotation/json_annotation.dart';

import 'package:edrak/data/models/values.dart';

part 'phone_message.g.dart';

/// Everything the phone sends over the WebSocket.
sealed class PhoneMessage {
  const PhoneMessage();

  /// Used by the fake back end and the tests; the real one is the server.
  factory PhoneMessage.fromJson(Map<String, dynamic> json) =>
      switch (json['type']) {
        Hello.type => _$HelloFromJson(json),
        SendMessage.type => _$SendMessageFromJson(json),
        Ack.type => _$AckFromJson(json),
        Read.type => _$ReadFromJson(json),
        SendTyping.type => _$SendTypingFromJson(json),
        SendFeedback.type => _$SendFeedbackFromJson(json),
        Ping.type => const Ping(),
        _ => throw const FormatException('Unknown phone message'),
      };

  Map<String, dynamic> toJson();
}

/// The first message, within 5 seconds.
@JsonSerializable()
class Hello extends PhoneMessage {
  const Hello({
    required this.token,
    required this.deviceId,
    required this.appVersion,
    required this.protocol,
  });

  static const type = 'hello';

  final String token;
  final String deviceId;
  final String appVersion;
  final int protocol;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$HelloToJson(this)};
}

@JsonSerializable()
class SendMessage extends PhoneMessage {
  const SendMessage({
    required this.clientId,
    required this.conversationId,
    required this.text,
  });

  static const type = 'message.send';

  /// The most letters one message may have.
  static const maxLength = 4000;

  final String clientId;
  final String conversationId;
  final String text;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$SendMessageToJson(this)};
}

/// Sent only after the phone saved the items.
@JsonSerializable()
class Ack extends PhoneMessage {
  const Ack({required this.itemIds});

  static const type = 'ack';

  final List<String> itemIds;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$AckToJson(this)};
}

@JsonSerializable()
class Read extends PhoneMessage {
  const Read({required this.conversationId, required this.upToSeq});

  static const type = 'read';

  final String conversationId;
  final int upToSeq;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$ReadToJson(this)};
}

@JsonSerializable()
class SendTyping extends PhoneMessage {
  const SendTyping({required this.conversationId, required this.on});

  static const type = 'typing';

  final String conversationId;
  final bool on;

  @override
  Map<String, dynamic> toJson() => {'type': type, ..._$SendTypingToJson(this)};
}

@Seconds()
@JsonSerializable()
class SendFeedback extends PhoneMessage {
  const SendFeedback({
    required this.clientId,
    required this.cardId,
    required this.revision,
    required this.slotId,
    required this.kind,
    required this.at,
  });

  static const type = 'feedback';

  final String clientId;
  final String cardId;
  final int revision;
  final String? slotId;
  final FeedbackKind kind;
  final DateTime at;

  @override
  Map<String, dynamic> toJson() => {
    'type': type,
    ..._$SendFeedbackToJson(this),
  };
}

class Ping extends PhoneMessage {
  const Ping();

  static const type = 'ping';

  @override
  Map<String, dynamic> toJson() => {'type': type};
}
