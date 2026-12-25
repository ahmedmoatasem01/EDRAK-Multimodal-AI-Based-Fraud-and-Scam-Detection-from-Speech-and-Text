import 'package:json_annotation/json_annotation.dart';

/// The fixed values of the phone protocol (`contracts/phone_protocol.schema.json`).
///
/// A newer server may send a value this app does not know. Where that is possible, the field names the value to use
/// then, and it is always the careful one: an unknown state of a part counts as "off", never as protected.

@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum Level { safe, caution, warn, helpNow }

@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum RiskyAction {
  transferValue,
  discloseSecret,
  grantAccess,
  openOrExecute,
  changeSecuritySetting,
  bypassVerification,
  moveChannel,
  receiveOrForwardFunds,
  sendMedia,
}

@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum ObjectType {
  money,
  otp,
  pin,
  password,
  card,
  accountLogin,
  accessId,
  remoteAccess,
  app,
  link,
  nationalId,
  photos,
  iban,
  channel,
  setting,
  verification,
  other,
}

enum LinkRisk { low, medium, high }

@JsonEnum(fieldRename: FieldRename.snake)
enum FeedbackKind {
  dismiss,
  reportMissedScam,
  markFalseAlarm,
  alreadyDidIt,
  blockContact,
  displayed,
}

@JsonEnum(fieldRename: FieldRename.snake)
enum MessageChannel { chat, voiceNote }

enum CallState { ringing, answered, connecting, connected, ended }

@JsonEnum(fieldRename: FieldRename.snake)
enum EndReason {
  hungUp,
  declined,
  noticeDeclined,
  missed,
  busy,
  cancelled,
  failed,
}

/// `on`: a real model checks. `basic`: the keyword stand-in checks. `off`: nothing checks (rule R10).
enum PartState { on, basic, off }

@JsonEnum(fieldRename: FieldRename.snake)
enum RejectCode {
  tooLong,
  notYourChat,
  accountGone,
  suspended,
  slowDown,
  badRequest,
}

@JsonEnum(fieldRename: FieldRename.snake)
enum SignedOutWhy { otherPhone, suspended, deleted, expired }

enum DevicePlatform { android, ios }

enum AccountStatus { active, suspended, deleting }

@JsonEnum(fieldRename: FieldRename.snake)
enum ReportKind { person, missedScam }

@JsonEnum(fieldRename: FieldRename.snake)
enum ReportReason { scam, fakeIdentity, abuse, other }

@JsonEnum(fieldRename: FieldRename.snake)
enum SandboxKind { testPayment, testCode }

/// Times travel as UTC seconds since 1970, with fractions.
class Seconds implements JsonConverter<DateTime, num> {
  const Seconds();

  @override
  DateTime fromJson(num json) => DateTime.fromMicrosecondsSinceEpoch(
    (json * 1000000).round(),
    isUtc: true,
  );

  @override
  num toJson(DateTime object) => object.microsecondsSinceEpoch / 1000000;
}
