import 'package:flutter/foundation.dart';

import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';

/// Everything the server offers to the app. Two things fill it: the fake back end, and later the real one (4.9, 5.9).
///
/// Every request may throw [OfflineException] or [BackendException]. Tokens never leave the back end.
abstract interface class Backend {
  // The live connection. `start` says hello and connects again by itself after a break.
  void start();
  Future<void> close();
  ValueListenable<bool> get online;

  /// Items come again after each new connection until an [Ack] names them.
  Stream<ServerMessage> get messages;

  /// False when there is no connection. Then nothing was sent, and the caller keeps the message.
  bool send(PhoneMessage message);

  // Sign-in. The answer says whether the account is new.
  Future<void> startEmail(String email);
  Future<bool> verifyEmail({
    required String email,
    required String code,
    String? invite,
  });
  Future<bool> signInWithGoogle({required String idToken, String? invite});
  Future<void> signOut();

  // Me
  Future<Profile> profile();
  Future<Profile> changeName(String displayName);
  Future<Profile> consent(String version);
  Future<void> savePushAddress(PushAddress address);
  Future<void> deleteAccount();

  // People
  Future<List<Contact>> contacts();
  Future<Person> findPerson(String email);
  Future<Contact> saveContact(NewContact contact);
  Future<Contact> renameContact(String accountId, String savedName);
  Future<Contact> removeContact(String accountId);
  Future<void> block(String accountId, [Block fromWarning]);
  Future<void> unblock(String accountId);

  // Chats
  Future<List<Conversation>> conversations();
  Future<Conversation> openConversation(String accountId);
  Future<Decision?> protection(String conversationId);
  Future<SentNote> sendNote(NewNote note, Uint8List audio);
  Future<Uint8List> noteAudio(String noteId);
  Future<void> noteReceived(String noteId);

  // Calls

  /// The phone knows of a call before the server told the app. The connection comes back for it, also when nobody sees
  /// the app.
  void expectCall(String callId);
  Future<StartedCall> startCall(NewCall call);
  Future<CallState> answerCall(String callId);
  Future<CallState> declineCall(String callId);
  Future<CallState> cancelCall(String callId);
  Future<CallState> endCall(String callId);
  Future<CallState> acceptNotice(String callId, {required bool accept});
  Future<CallAccess> joinCall(String callId);
  Future<CallInfo> callInfo(String callId);

  // The rest
  Future<void> report(Report report);
  Future<void> sandboxAction(SandboxAction action);
  Future<ServerConfig> config();
}

/// The server said no. [code] is one of the fixed codes of the protocol.
class BackendException implements Exception {
  const BackendException(this.code, {this.retryAfter = Duration.zero});

  final String code;
  final Duration retryAfter;

  @override
  String toString() => 'BackendException($code)';
}

/// The server could not be reached.
class OfflineException implements Exception {
  const OfflineException();

  @override
  String toString() => 'OfflineException';
}
