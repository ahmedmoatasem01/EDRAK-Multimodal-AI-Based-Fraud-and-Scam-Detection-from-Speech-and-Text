import 'dart:async';

import 'package:uuid/uuid.dart';

import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';

/// Plays the protected person and does what a phone must do: acknowledge, mark as read, send again after a break. The
/// screens of phase 2 take over one part after the other; until then a script can run to its end without them.
class ScriptedPhone {
  ScriptedPhone(this._backend) {
    _subscriptions = [
      _backend.messages.listen(_onMessage),
      _backend.says.listen((say) {
        _unsent.add(
          SendMessage(
            clientId: const Uuid().v4(),
            conversationId: say.conversationId,
            text: say.text,
          ),
        );
        _sendWaiting();
      }),
    ];
    _backend.online.addListener(_sendWaiting);
  }

  final FakeBackend _backend;
  late final List<StreamSubscription<void>> _subscriptions;
  final _unsent = <SendMessage>[];

  Future<void> close() async {
    _backend.online.removeListener(_sendWaiting);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
  }

  void _sendWaiting() {
    if (_backend.online.value) _unsent.forEach(_backend.send);
  }

  void _onMessage(ServerMessage message) {
    switch (message) {
      case Accepted(:final clientId) || Rejected(:final clientId):
        _unsent.removeWhere((unsent) => unsent.clientId == clientId);
      case MessageItem(:final itemId, :final conversationId, :final seq):
        _backend
          ..send(Ack(itemIds: [itemId]))
          ..send(Read(conversationId: conversationId, upToSeq: seq));
      case ServerItem(:final itemId):
        _backend.send(Ack(itemIds: [itemId]));
      case CallUpdate(state: CallState.ringing, :final callId):
        unawaited(_answer(callId));
      default:
        break;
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
