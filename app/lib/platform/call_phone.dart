import 'dart:async';

import 'package:edrak_calls/edrak_calls.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/config.dart';

/// Who calls, for the moment when the app is closed. [saved] is false for somebody who is not in the contacts.
typedef CallerName = ({String name, bool saved});

/// What the person did with a call outside of the pages of the app: on the line of the notification.
enum CallWish { answered, declined, hungUp }

/// The call as the phone itself sees it: it rings, also when the app is closed, it stays alive while two people talk, and
/// its page may lie over the lock.
abstract interface class CallPhone {
  /// With the id of the call.
  Stream<(CallWish, String)> get wishes;

  /// By the id of the chat. The phone keeps them encrypted, only for the ringing.
  Future<void> know(String server, Map<String, CallerName> names);

  /// Nobody is signed in any more, so nothing rings.
  Future<void> forget();

  Future<void> ring(String callId, CallerName? who);

  /// Picked up, or calling. [since]: they hear each other from then on.
  Future<void> talk(String callId, CallerName? who, {DateTime? since});
  Future<void> end(String callId);

  /// The page of a call may lie over the lock of the phone, and no other page.
  Future<void> showCall();

  /// Before the page of the call closes. [ask]: the person goes on into the app, so the phone asks for its PIN.
  Future<void> leaveCall({required bool ask});

  /// Puts the app away without closing it.
  Future<void> hide();
}

final callPhoneProvider = Provider<CallPhone>(
  (_) => !Config.fakeBackend && defaultTargetPlatform == TargetPlatform.android
      ? _AndroidPhone()
      : const NoCallPhone(),
);

/// With the fake back end only the page rings.
class NoCallPhone implements CallPhone {
  const NoCallPhone();

  @override
  Stream<(CallWish, String)> get wishes => const Stream.empty();

  @override
  Future<void> know(String server, Map<String, CallerName> names) async {}

  @override
  Future<void> forget() async {}

  @override
  Future<void> ring(String callId, CallerName? who) async {}

  @override
  Future<void> talk(String callId, CallerName? who, {DateTime? since}) async {}

  @override
  Future<void> end(String callId) async {}

  @override
  Future<void> showCall() async {}

  @override
  Future<void> leaveCall({required bool ask}) async {}

  @override
  Future<void> hide() async {}
}

class _AndroidPhone implements CallPhone {
  // It lives as long as the app.
  final _wishes = StreamController<(CallWish, String)>();
  bool _listens = false;

  @override
  Stream<(CallWish, String)> get wishes {
    if (!_listens) {
      _listens = true;
      unawaited(_listen());
    }
    return _wishes.stream;
  }

  Future<void> _listen() => _quietly(() async {
    final answered = await AndroidCalls.listen((what, callId) {
      final wish = CallWish.values.asNameMap()[what];
      if (wish != null) _wishes.add((wish, callId));
    });
    if (answered != null) _wishes.add((CallWish.answered, answered));
  });

  /// The page of the app shows the call in any case.
  static Future<void> _quietly(Future<void> Function() work) async {
    try {
      await work();
    } on PlatformException {
      // Nothing to do about it.
    }
  }

  @override
  Future<void> know(String server, Map<String, CallerName> names) => _quietly(
    () => AndroidCalls.know({
      'server': server,
      'names': {
        for (final MapEntry(:key, :value) in names.entries)
          key: {'name': value.name, 'saved': value.saved},
      },
    }),
  );

  @override
  Future<void> forget() => _quietly(AndroidCalls.forget);

  @override
  Future<void> ring(String callId, CallerName? who) => _quietly(
    () => AndroidCalls.ring(callId, name: who?.name, saved: who?.saved ?? true),
  );

  @override
  Future<void> talk(String callId, CallerName? who, {DateTime? since}) =>
      _quietly(() => AndroidCalls.talk(callId, name: who?.name, since: since));

  @override
  Future<void> end(String callId) => _quietly(() => AndroidCalls.end(callId));

  @override
  Future<void> showCall() => _quietly(AndroidCalls.showCall);

  @override
  Future<void> leaveCall({required bool ask}) =>
      _quietly(() => AndroidCalls.leaveCall(ask: ask));

  @override
  Future<void> hide() => _quietly(AndroidCalls.hide);
}
