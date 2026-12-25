import 'dart:async';

import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';

/// Does what the protected person does in a script: writes their lines through [write], as if they had typed them.
/// Until the ringing page exists (2.17) it also answers calls, as if they had tapped "Accept".
class ScriptedPerson {
  ScriptedPerson(
    this._backend, {
    required void Function(String conversationId, String text) write,
    required bool Function(String callId) callsMe,
  }) {
    _subscriptions = [
      _backend.says.listen((say) => write(say.conversationId, say.text)),
      _backend.messages.listen((message) {
        if (message case CallUpdate(state: CallState.ringing, :final callId)) {
          _pickUp?.cancel();
          _pickUp = Timer(_ringsFor, () {
            if (callsMe(callId)) unawaited(_answer(callId));
          });
        }
      }),
    ];
  }

  final FakeBackend _backend;
  late final List<StreamSubscription<void>> _subscriptions;
  static const _ringsFor = Duration(seconds: 2);
  Timer? _pickUp;

  void close() {
    _pickUp?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
  }

  Future<void> _answer(String callId) async {
    try {
      await _backend.answerCall(callId);
      await _backend.acceptNotice(callId, accept: true);
    } on BackendException {
      // The call ended first.
    } on OfflineException {
      // It rings on, and ends as missed.
    }
  }
}
