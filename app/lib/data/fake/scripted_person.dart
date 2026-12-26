import 'dart:async';

import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';

/// Does what the protected person does in a script: writes their lines through [write], as if they had typed them.
/// Until the call screen exists (2.8) it also answers calls.
class ScriptedPerson {
  ScriptedPerson(
    this._backend, {
    required void Function(String conversationId, String text) write,
  }) {
    _subscriptions = [
      _backend.says.listen((say) => write(say.conversationId, say.text)),
      _backend.messages.listen((message) {
        if (message case CallUpdate(state: CallState.ringing, :final callId)) {
          unawaited(_answer(callId));
        }
      }),
    ];
  }

  final FakeBackend _backend;
  late final List<StreamSubscription<void>> _subscriptions;

  void close() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
  }

  Future<void> _answer(String callId) async {
    try {
      await _backend.answerCall(callId);
      await _backend.acceptNotice(callId, accept: true);
      await _backend.joinCall(callId);
    } on BackendException {
      // The call ended first.
    } on OfflineException {
      // It rings on, and ends as missed.
    }
  }
}
