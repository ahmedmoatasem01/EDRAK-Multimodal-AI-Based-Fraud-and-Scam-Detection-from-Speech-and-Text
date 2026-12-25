// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'rest.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Device _$DeviceFromJson(Map<String, dynamic> json) => Device(
  deviceId: json['device_id'] as String,
  platform: $enumDecode(_$DevicePlatformEnumMap, json['platform']),
  appVersion: json['app_version'] as String,
);

Map<String, dynamic> _$DeviceToJson(Device instance) => <String, dynamic>{
  'device_id': instance.deviceId,
  'platform': _$DevicePlatformEnumMap[instance.platform]!,
  'app_version': instance.appVersion,
};

const _$DevicePlatformEnumMap = {
  DevicePlatform.android: 'android',
  DevicePlatform.ios: 'ios',
};

EmailStart _$EmailStartFromJson(Map<String, dynamic> json) =>
    EmailStart(email: json['email'] as String);

Map<String, dynamic> _$EmailStartToJson(EmailStart instance) =>
    <String, dynamic>{'email': instance.email};

EmailVerify _$EmailVerifyFromJson(Map<String, dynamic> json) => EmailVerify(
  email: json['email'] as String,
  code: json['code'] as String,
  device: Device.fromJson(json['device'] as Map<String, dynamic>),
  invite: json['invite'] as String?,
);

Map<String, dynamic> _$EmailVerifyToJson(EmailVerify instance) =>
    <String, dynamic>{
      'email': instance.email,
      'code': instance.code,
      'device': instance.device.toJson(),
      'invite': ?instance.invite,
    };

GoogleSignIn _$GoogleSignInFromJson(Map<String, dynamic> json) => GoogleSignIn(
  idToken: json['id_token'] as String,
  device: Device.fromJson(json['device'] as Map<String, dynamic>),
  invite: json['invite'] as String?,
);

Map<String, dynamic> _$GoogleSignInToJson(GoogleSignIn instance) =>
    <String, dynamic>{
      'id_token': instance.idToken,
      'device': instance.device.toJson(),
      'invite': ?instance.invite,
    };

RefreshRequest _$RefreshRequestFromJson(Map<String, dynamic> json) =>
    RefreshRequest(refresh: json['refresh'] as String);

Map<String, dynamic> _$RefreshRequestToJson(RefreshRequest instance) =>
    <String, dynamic>{'refresh': instance.refresh};

Tokens _$TokensFromJson(Map<String, dynamic> json) => Tokens(
  access: json['access'] as String,
  refresh: json['refresh'] as String,
);

Map<String, dynamic> _$TokensToJson(Tokens instance) => <String, dynamic>{
  'access': instance.access,
  'refresh': instance.refresh,
};

SignedIn _$SignedInFromJson(Map<String, dynamic> json) => SignedIn(
  access: json['access'] as String,
  refresh: json['refresh'] as String,
  accountId: json['account_id'] as String,
  isNew: json['is_new'] as bool,
);

Map<String, dynamic> _$SignedInToJson(SignedIn instance) => <String, dynamic>{
  'access': instance.access,
  'refresh': instance.refresh,
  'account_id': instance.accountId,
  'is_new': instance.isNew,
};

Profile _$ProfileFromJson(Map<String, dynamic> json) => Profile(
  accountId: json['account_id'] as String,
  displayName: json['display_name'] as String,
  verifiedBusiness: json['verified_business'] as bool,
  status: $enumDecode(_$AccountStatusEnumMap, json['status']),
  consentVersion: json['consent_version'] as String?,
);

Map<String, dynamic> _$ProfileToJson(Profile instance) => <String, dynamic>{
  'account_id': instance.accountId,
  'display_name': instance.displayName,
  'verified_business': instance.verifiedBusiness,
  'status': _$AccountStatusEnumMap[instance.status]!,
  'consent_version': instance.consentVersion,
};

const _$AccountStatusEnumMap = {
  AccountStatus.active: 'active',
  AccountStatus.suspended: 'suspended',
  AccountStatus.deleting: 'deleting',
};

NameChange _$NameChangeFromJson(Map<String, dynamic> json) =>
    NameChange(displayName: json['display_name'] as String);

Map<String, dynamic> _$NameChangeToJson(NameChange instance) =>
    <String, dynamic>{'display_name': instance.displayName};

Consent _$ConsentFromJson(Map<String, dynamic> json) => Consent(
  version: json['version'] as String,
  ageOk: json['age_ok'] as bool,
  accepted: json['accepted'] as bool,
);

Map<String, dynamic> _$ConsentToJson(Consent instance) => <String, dynamic>{
  'version': instance.version,
  'age_ok': instance.ageOk,
  'accepted': instance.accepted,
};

PushAddress _$PushAddressFromJson(Map<String, dynamic> json) => PushAddress(
  pushToken: json['push_token'] as String?,
  voipToken: json['voip_token'] as String?,
  fullScreenOk: json['full_screen_ok'] as bool,
);

Map<String, dynamic> _$PushAddressToJson(PushAddress instance) =>
    <String, dynamic>{
      'push_token': instance.pushToken,
      'voip_token': instance.voipToken,
      'full_screen_ok': instance.fullScreenOk,
    };

Person _$PersonFromJson(Map<String, dynamic> json) => Person(
  accountId: json['account_id'] as String,
  displayName: json['display_name'] as String,
  verifiedBusiness: json['verified_business'] as bool,
);

Map<String, dynamic> _$PersonToJson(Person instance) => <String, dynamic>{
  'account_id': instance.accountId,
  'display_name': instance.displayName,
  'verified_business': instance.verifiedBusiness,
};

Contact _$ContactFromJson(Map<String, dynamic> json) => Contact(
  accountId: json['account_id'] as String,
  displayName: json['display_name'] as String,
  savedName: json['saved_name'] as String?,
  verifiedBusiness: json['verified_business'] as bool,
  officialDomains: (json['official_domains'] as List<dynamic>)
      .map((e) => e as String)
      .toList(),
  blocked: json['blocked'] as bool,
  conversationId: json['conversation_id'] as String?,
);

Map<String, dynamic> _$ContactToJson(Contact instance) => <String, dynamic>{
  'account_id': instance.accountId,
  'display_name': instance.displayName,
  'saved_name': instance.savedName,
  'verified_business': instance.verifiedBusiness,
  'official_domains': instance.officialDomains,
  'blocked': instance.blocked,
  'conversation_id': instance.conversationId,
};

NewContact _$NewContactFromJson(Map<String, dynamic> json) => NewContact(
  accountId: json['account_id'] as String,
  savedName: json['saved_name'] as String,
);

Map<String, dynamic> _$NewContactToJson(NewContact instance) =>
    <String, dynamic>{
      'account_id': instance.accountId,
      'saved_name': instance.savedName,
    };

SavedNameChange _$SavedNameChangeFromJson(Map<String, dynamic> json) =>
    SavedNameChange(savedName: json['saved_name'] as String);

Map<String, dynamic> _$SavedNameChangeToJson(SavedNameChange instance) =>
    <String, dynamic>{'saved_name': instance.savedName};

Block _$BlockFromJson(Map<String, dynamic> json) => Block(
  cardId: json['card_id'] as String?,
  revision: (json['revision'] as num?)?.toInt(),
);

Map<String, dynamic> _$BlockToJson(Block instance) => <String, dynamic>{
  'card_id': ?instance.cardId,
  'revision': ?instance.revision,
};

Conversation _$ConversationFromJson(Map<String, dynamic> json) => Conversation(
  conversationId: json['conversation_id'] as String,
  accountId: json['account_id'] as String,
  deliveredUpTo: (json['delivered_up_to'] as num).toInt(),
  readUpTo: (json['read_up_to'] as num).toInt(),
);

Map<String, dynamic> _$ConversationToJson(Conversation instance) =>
    <String, dynamic>{
      'conversation_id': instance.conversationId,
      'account_id': instance.accountId,
      'delivered_up_to': instance.deliveredUpTo,
      'read_up_to': instance.readUpTo,
    };

OpenConversation _$OpenConversationFromJson(Map<String, dynamic> json) =>
    OpenConversation(accountId: json['account_id'] as String);

Map<String, dynamic> _$OpenConversationToJson(OpenConversation instance) =>
    <String, dynamic>{'account_id': instance.accountId};

NewNote _$NewNoteFromJson(Map<String, dynamic> json) => NewNote(
  clientId: json['client_id'] as String,
  conversationId: json['conversation_id'] as String,
  durationS: (json['duration_s'] as num).toDouble(),
  sha256: json['sha256'] as String,
);

Map<String, dynamic> _$NewNoteToJson(NewNote instance) => <String, dynamic>{
  'client_id': instance.clientId,
  'conversation_id': instance.conversationId,
  'duration_s': instance.durationS,
  'sha256': instance.sha256,
};

SentNote _$SentNoteFromJson(Map<String, dynamic> json) => SentNote(
  eventId: json['event_id'] as String,
  seq: (json['seq'] as num).toInt(),
  noteId: json['note_id'] as String,
);

Map<String, dynamic> _$SentNoteToJson(SentNote instance) => <String, dynamic>{
  'event_id': instance.eventId,
  'seq': instance.seq,
  'note_id': instance.noteId,
};

NewCall _$NewCallFromJson(Map<String, dynamic> json) => NewCall(
  clientId: json['client_id'] as String,
  conversationId: json['conversation_id'] as String,
  noticeOk: json['notice_ok'] as bool,
);

Map<String, dynamic> _$NewCallToJson(NewCall instance) => <String, dynamic>{
  'client_id': instance.clientId,
  'conversation_id': instance.conversationId,
  'notice_ok': instance.noticeOk,
};

StartedCall _$StartedCallFromJson(Map<String, dynamic> json) => StartedCall(
  callId: json['call_id'] as String,
  state: $enumDecode(_$CallStateEnumMap, json['state']),
);

Map<String, dynamic> _$StartedCallToJson(StartedCall instance) =>
    <String, dynamic>{
      'call_id': instance.callId,
      'state': _$CallStateEnumMap[instance.state]!,
    };

const _$CallStateEnumMap = {
  CallState.ringing: 'ringing',
  CallState.answered: 'answered',
  CallState.connecting: 'connecting',
  CallState.connected: 'connected',
  CallState.ended: 'ended',
};

CallStateAnswer _$CallStateAnswerFromJson(Map<String, dynamic> json) =>
    CallStateAnswer(state: $enumDecode(_$CallStateEnumMap, json['state']));

Map<String, dynamic> _$CallStateAnswerToJson(CallStateAnswer instance) =>
    <String, dynamic>{'state': _$CallStateEnumMap[instance.state]!};

CallNotice _$CallNoticeFromJson(Map<String, dynamic> json) =>
    CallNotice(accept: json['accept'] as bool);

Map<String, dynamic> _$CallNoticeToJson(CallNotice instance) =>
    <String, dynamic>{'accept': instance.accept};

CallAccess _$CallAccessFromJson(Map<String, dynamic> json) => CallAccess(
  livekitUrl: json['livekit_url'] as String,
  livekitToken: json['livekit_token'] as String,
);

Map<String, dynamic> _$CallAccessToJson(CallAccess instance) =>
    <String, dynamic>{
      'livekit_url': instance.livekitUrl,
      'livekit_token': instance.livekitToken,
    };

CallInfo _$CallInfoFromJson(Map<String, dynamic> json) => CallInfo(
  state: $enumDecode(_$CallStateEnumMap, json['state']),
  endReason: $enumDecodeNullable(
    _$EndReasonEnumMap,
    json['end_reason'],
    unknownValue: EndReason.failed,
  ),
  otherAccountId: json['other_account_id'] as String,
);

Map<String, dynamic> _$CallInfoToJson(CallInfo instance) => <String, dynamic>{
  'state': _$CallStateEnumMap[instance.state]!,
  'end_reason': _$EndReasonEnumMap[instance.endReason],
  'other_account_id': instance.otherAccountId,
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

Report _$ReportFromJson(Map<String, dynamic> json) => Report(
  clientId: json['client_id'] as String,
  kind: $enumDecode(_$ReportKindEnumMap, json['kind']),
  reason: $enumDecode(_$ReportReasonEnumMap, json['reason']),
  conversationId: json['conversation_id'] as String?,
  eventId: json['event_id'] as String?,
  accountId: json['account_id'] as String?,
);

Map<String, dynamic> _$ReportToJson(Report instance) => <String, dynamic>{
  'client_id': instance.clientId,
  'kind': _$ReportKindEnumMap[instance.kind]!,
  'reason': _$ReportReasonEnumMap[instance.reason]!,
  'conversation_id': ?instance.conversationId,
  'event_id': ?instance.eventId,
  'account_id': ?instance.accountId,
};

const _$ReportKindEnumMap = {
  ReportKind.person: 'person',
  ReportKind.missedScam: 'missed_scam',
};

const _$ReportReasonEnumMap = {
  ReportReason.scam: 'scam',
  ReportReason.fakeIdentity: 'fake_identity',
  ReportReason.abuse: 'abuse',
  ReportReason.other: 'other',
};

SavedReport _$SavedReportFromJson(Map<String, dynamic> json) =>
    SavedReport(reportId: json['report_id'] as String);

Map<String, dynamic> _$SavedReportToJson(SavedReport instance) =>
    <String, dynamic>{'report_id': instance.reportId};

SandboxAction _$SandboxActionFromJson(Map<String, dynamic> json) =>
    SandboxAction(
      clientId: json['client_id'] as String,
      conversationId: json['conversation_id'] as String,
      kind: $enumDecode(_$SandboxKindEnumMap, json['kind']),
    );

Map<String, dynamic> _$SandboxActionToJson(SandboxAction instance) =>
    <String, dynamic>{
      'client_id': instance.clientId,
      'conversation_id': instance.conversationId,
      'kind': _$SandboxKindEnumMap[instance.kind]!,
    };

const _$SandboxKindEnumMap = {
  SandboxKind.testPayment: 'test_payment',
  SandboxKind.testCode: 'test_code',
};

ServerConfig _$ServerConfigFromJson(Map<String, dynamic> json) => ServerConfig(
  minAppVersion: json['min_app_version'] as String,
  protocol: (json['protocol'] as num).toInt(),
  parts: Parts.fromJson(json['parts'] as Map<String, dynamic>),
);

Map<String, dynamic> _$ServerConfigToJson(ServerConfig instance) =>
    <String, dynamic>{
      'min_app_version': instance.minAppVersion,
      'protocol': instance.protocol,
      'parts': instance.parts.toJson(),
    };
