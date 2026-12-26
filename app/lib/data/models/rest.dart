import 'package:json_annotation/json_annotation.dart';

import 'package:edrak/data/models/parts.dart';
import 'package:edrak/data/models/values.dart';

part 'rest.g.dart';

// The bodies of the REST requests and answers (Appendix C of the plan).

/// The phone itself, sent at sign-in.
@JsonSerializable()
class Device {
  const Device({
    required this.deviceId,
    required this.platform,
    required this.appVersion,
  });

  factory Device.fromJson(Map<String, dynamic> json) => _$DeviceFromJson(json);

  final String deviceId;
  final DevicePlatform platform;
  final String appVersion;

  Map<String, dynamic> toJson() => _$DeviceToJson(this);
}

@JsonSerializable()
class EmailStart {
  const EmailStart({required this.email});

  factory EmailStart.fromJson(Map<String, dynamic> json) =>
      _$EmailStartFromJson(json);

  final String email;

  Map<String, dynamic> toJson() => _$EmailStartToJson(this);
}

/// [invite] only for a new account.
@JsonSerializable()
class EmailVerify {
  const EmailVerify({
    required this.email,
    required this.code,
    required this.device,
    this.invite,
  });

  factory EmailVerify.fromJson(Map<String, dynamic> json) =>
      _$EmailVerifyFromJson(json);

  final String email;
  final String code;
  final Device device;
  @JsonKey(includeIfNull: false)
  final String? invite;

  Map<String, dynamic> toJson() => _$EmailVerifyToJson(this);
}

/// [invite] only for a new account.
@JsonSerializable()
class GoogleSignIn {
  const GoogleSignIn({
    required this.idToken,
    required this.device,
    this.invite,
  });

  factory GoogleSignIn.fromJson(Map<String, dynamic> json) =>
      _$GoogleSignInFromJson(json);

  final String idToken;
  final Device device;
  @JsonKey(includeIfNull: false)
  final String? invite;

  Map<String, dynamic> toJson() => _$GoogleSignInToJson(this);
}

/// For a new access token, and to sign out.
@JsonSerializable()
class RefreshRequest {
  const RefreshRequest({required this.refresh});

  factory RefreshRequest.fromJson(Map<String, dynamic> json) =>
      _$RefreshRequestFromJson(json);

  final String refresh;

  Map<String, dynamic> toJson() => _$RefreshRequestToJson(this);
}

@JsonSerializable()
class Tokens {
  const Tokens({required this.access, required this.refresh});

  factory Tokens.fromJson(Map<String, dynamic> json) => _$TokensFromJson(json);

  final String access;
  final String refresh;

  Map<String, dynamic> toJson() => _$TokensToJson(this);
}

@JsonSerializable()
class SignedIn {
  const SignedIn({
    required this.access,
    required this.refresh,
    required this.accountId,
    required this.isNew,
  });

  factory SignedIn.fromJson(Map<String, dynamic> json) =>
      _$SignedInFromJson(json);

  final String access;
  final String refresh;
  final String accountId;
  final bool isNew;

  Map<String, dynamic> toJson() => _$SignedInToJson(this);
}

/// My own account. [consentVersion] is null until the person agreed.
@JsonSerializable()
class Profile {
  const Profile({
    required this.accountId,
    required this.displayName,
    required this.verifiedBusiness,
    required this.status,
    required this.consentVersion,
  });

  factory Profile.fromJson(Map<String, dynamic> json) =>
      _$ProfileFromJson(json);

  final String accountId;
  final String displayName;
  final bool verifiedBusiness;
  final AccountStatus status;
  final String? consentVersion;

  Map<String, dynamic> toJson() => _$ProfileToJson(this);
}

@JsonSerializable()
class NameChange {
  const NameChange({required this.displayName});

  factory NameChange.fromJson(Map<String, dynamic> json) =>
      _$NameChangeFromJson(json);

  final String displayName;

  Map<String, dynamic> toJson() => _$NameChangeToJson(this);
}

/// Sent only when the person agrees. Saying no sends nothing.
@JsonSerializable()
class Consent {
  const Consent({
    required this.version,
    required this.ageOk,
    required this.accepted,
  });

  factory Consent.fromJson(Map<String, dynamic> json) =>
      _$ConsentFromJson(json);

  final String version;
  final bool ageOk;
  final bool accepted;

  Map<String, dynamic> toJson() => _$ConsentToJson(this);
}

/// Where a push reaches this phone. [voipToken] only on iPhone.
@JsonSerializable()
class PushAddress {
  const PushAddress({
    required this.pushToken,
    required this.voipToken,
    required this.fullScreenOk,
  });

  factory PushAddress.fromJson(Map<String, dynamic> json) =>
      _$PushAddressFromJson(json);

  final String? pushToken;
  final String? voipToken;
  final bool fullScreenOk;

  Map<String, dynamic> toJson() => _$PushAddressToJson(this);
}

/// Another account, found by its exact email.
@JsonSerializable()
class Person {
  const Person({
    required this.accountId,
    required this.displayName,
    required this.verifiedBusiness,
  });

  factory Person.fromJson(Map<String, dynamic> json) => _$PersonFromJson(json);

  final String accountId;
  final String displayName;
  final bool verifiedBusiness;

  Map<String, dynamic> toJson() => _$PersonToJson(this);
}

/// [savedName] is null when the person is not saved.
@JsonSerializable()
class Contact {
  const Contact({
    required this.accountId,
    required this.displayName,
    required this.savedName,
    required this.verifiedBusiness,
    required this.officialDomains,
    required this.blocked,
    required this.conversationId,
  });

  factory Contact.fromJson(Map<String, dynamic> json) =>
      _$ContactFromJson(json);

  final String accountId;
  final String displayName;
  final String? savedName;
  final bool verifiedBusiness;
  final List<String> officialDomains;
  final bool blocked;
  final String? conversationId;

  Contact copyWith({bool? blocked}) => Contact(
    accountId: accountId,
    displayName: displayName,
    savedName: savedName,
    verifiedBusiness: verifiedBusiness,
    officialDomains: officialDomains,
    blocked: blocked ?? this.blocked,
    conversationId: conversationId,
  );

  Map<String, dynamic> toJson() => _$ContactToJson(this);
}

@JsonSerializable()
class NewContact {
  const NewContact({required this.accountId, required this.savedName});

  factory NewContact.fromJson(Map<String, dynamic> json) =>
      _$NewContactFromJson(json);

  final String accountId;
  final String savedName;

  Map<String, dynamic> toJson() => _$NewContactToJson(this);
}

@JsonSerializable()
class SavedNameChange {
  const SavedNameChange({required this.savedName});

  factory SavedNameChange.fromJson(Map<String, dynamic> json) =>
      _$SavedNameChangeFromJson(json);

  final String savedName;

  Map<String, dynamic> toJson() => _$SavedNameChangeToJson(this);
}

/// The two fields only when the block comes from a warning.
@JsonSerializable()
class Block {
  const Block({this.cardId, this.revision});

  factory Block.fromJson(Map<String, dynamic> json) => _$BlockFromJson(json);

  @JsonKey(includeIfNull: false)
  final String? cardId;
  @JsonKey(includeIfNull: false)
  final int? revision;

  Map<String, dynamic> toJson() => _$BlockToJson(this);
}

/// [accountId] is the other person; the numbers say how far that person got and read the chat.
@JsonSerializable()
class Conversation {
  const Conversation({
    required this.conversationId,
    required this.accountId,
    required this.deliveredUpTo,
    required this.readUpTo,
  });

  factory Conversation.fromJson(Map<String, dynamic> json) =>
      _$ConversationFromJson(json);

  final String conversationId;
  final String accountId;
  final int deliveredUpTo;
  final int readUpTo;

  Map<String, dynamic> toJson() => _$ConversationToJson(this);
}

@JsonSerializable()
class OpenConversation {
  const OpenConversation({required this.accountId});

  factory OpenConversation.fromJson(Map<String, dynamic> json) =>
      _$OpenConversationFromJson(json);

  final String accountId;

  Map<String, dynamic> toJson() => _$OpenConversationToJson(this);
}

/// The fields that go with the audio of a voice note.
@JsonSerializable()
class NewNote {
  const NewNote({
    required this.clientId,
    required this.conversationId,
    required this.durationS,
    required this.sha256,
  });

  factory NewNote.fromJson(Map<String, dynamic> json) =>
      _$NewNoteFromJson(json);

  final String clientId;
  final String conversationId;
  final double durationS;
  final String sha256;

  Map<String, dynamic> toJson() => _$NewNoteToJson(this);
}

@JsonSerializable()
class SentNote {
  const SentNote({
    required this.eventId,
    required this.seq,
    required this.noteId,
  });

  factory SentNote.fromJson(Map<String, dynamic> json) =>
      _$SentNoteFromJson(json);

  final String eventId;
  final int seq;
  final String noteId;

  Map<String, dynamic> toJson() => _$SentNoteToJson(this);
}

/// The caller accepts the notice before the ringing starts (rule R2).
@JsonSerializable()
class NewCall {
  const NewCall({
    required this.clientId,
    required this.conversationId,
    required this.noticeOk,
  });

  factory NewCall.fromJson(Map<String, dynamic> json) =>
      _$NewCallFromJson(json);

  final String clientId;
  final String conversationId;
  final bool noticeOk;

  Map<String, dynamic> toJson() => _$NewCallToJson(this);
}

@JsonSerializable()
class StartedCall {
  const StartedCall({required this.callId, required this.state});

  factory StartedCall.fromJson(Map<String, dynamic> json) =>
      _$StartedCallFromJson(json);

  final String callId;
  final CallState state;

  Map<String, dynamic> toJson() => _$StartedCallToJson(this);
}

@JsonSerializable()
class CallStateAnswer {
  const CallStateAnswer({required this.state});

  factory CallStateAnswer.fromJson(Map<String, dynamic> json) =>
      _$CallStateAnswerFromJson(json);

  final CallState state;

  Map<String, dynamic> toJson() => _$CallStateAnswerToJson(this);
}

@JsonSerializable()
class CallNotice {
  const CallNotice({required this.accept});

  factory CallNotice.fromJson(Map<String, dynamic> json) =>
      _$CallNoticeFromJson(json);

  final bool accept;

  Map<String, dynamic> toJson() => _$CallNoticeToJson(this);
}

/// The way into the call. Never logged.
@JsonSerializable()
class CallAccess {
  const CallAccess({required this.livekitUrl, required this.livekitToken});

  factory CallAccess.fromJson(Map<String, dynamic> json) =>
      _$CallAccessFromJson(json);

  final String livekitUrl;
  final String livekitToken;

  Map<String, dynamic> toJson() => _$CallAccessToJson(this);
}

@JsonSerializable()
class CallInfo {
  const CallInfo({
    required this.state,
    required this.endReason,
    required this.otherAccountId,
  });

  factory CallInfo.fromJson(Map<String, dynamic> json) =>
      _$CallInfoFromJson(json);

  final CallState state;
  @JsonKey(unknownEnumValue: EndReason.failed)
  final EndReason? endReason;
  final String otherAccountId;

  Map<String, dynamic> toJson() => _$CallInfoToJson(this);
}

/// A person needs [accountId]; a missed scam needs [conversationId] and [eventId].
@JsonSerializable()
class Report {
  const Report({
    required this.clientId,
    required this.kind,
    required this.reason,
    this.conversationId,
    this.eventId,
    this.accountId,
  });

  factory Report.fromJson(Map<String, dynamic> json) => _$ReportFromJson(json);

  final String clientId;
  final ReportKind kind;
  final ReportReason reason;
  @JsonKey(includeIfNull: false)
  final String? conversationId;
  @JsonKey(includeIfNull: false)
  final String? eventId;
  @JsonKey(includeIfNull: false)
  final String? accountId;

  Map<String, dynamic> toJson() => _$ReportToJson(this);
}

@JsonSerializable()
class SavedReport {
  const SavedReport({required this.reportId});

  factory SavedReport.fromJson(Map<String, dynamic> json) =>
      _$SavedReportFromJson(json);

  final String reportId;

  Map<String, dynamic> toJson() => _$SavedReportToJson(this);
}

/// Pilot only. The value itself is never sent.
@JsonSerializable()
class SandboxAction {
  const SandboxAction({
    required this.clientId,
    required this.conversationId,
    required this.kind,
  });

  factory SandboxAction.fromJson(Map<String, dynamic> json) =>
      _$SandboxActionFromJson(json);

  final String clientId;
  final String conversationId;
  final SandboxKind kind;

  Map<String, dynamic> toJson() => _$SandboxActionToJson(this);
}

@JsonSerializable()
class ServerConfig {
  const ServerConfig({
    required this.minAppVersion,
    required this.protocol,
    required this.parts,
  });

  factory ServerConfig.fromJson(Map<String, dynamic> json) =>
      _$ServerConfigFromJson(json);

  final String minAppVersion;
  final int protocol;
  final Parts parts;

  Map<String, dynamic> toJson() => _$ServerConfigToJson(this);
}
