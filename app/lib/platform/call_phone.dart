import 'dart:async';

import 'package:edrak_calls/edrak_calls.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/config.dart';

/// Who calls, for the moment when the app is closed. [saved] is false for somebody who is not in the contacts.
typedef CallerName = ({String name, bool saved});

/// What the person did with a call outside of the pages of the app: on the line of the notification, or on Apple's own
/// page. [rings]: nobody did anything yet, but the phone knows of the call from a push.
enum CallWish { rings, answered, declined, hungUp, muted, unmuted }

/// Keeps what happens before anybody listens, such as the tap that started the app. One listens at a time, and after a
/// sign-out the next one.
class Wishes {
  Wishes() {
    // Not while the one who listens is still being built.
    _out.onListen = () => scheduleMicrotask(() {
      if (!_out.hasListener) return;
      final early = [..._early];
      _early.clear();
      early.forEach(_out.add);
    });
  }

  final _out = StreamController<(CallWish, String)>.broadcast(sync: true);
  final _early = <(CallWish, String)>[];

  Stream<(CallWish, String)> get stream => _out.stream;

  void add((CallWish, String) wish) =>
      _out.hasListener ? _out.add(wish) : _early.add(wish);
}

/// The call as the phone itself sees it: it rings, also when the app is closed, it stays alive while two people talk, and
/// its page may lie over the lock.
abstract interface class CallPhone {
  /// With the id of the call.
  Stream<(CallWish, String)> get wishes;

  /// Null: the app takes the sound itself. An iPhone gives it to a call, and takes it back.
  ValueListenable<bool>? get sound;

  /// Where the pushes of calls reach an iPhone. Null on Android, which has one address for everything.
  ValueListenable<String?> get address;

  /// By the id of the chat. The phone keeps them encrypted, only for the ringing.
  Future<void> know(String server, Map<String, CallerName> names);

  /// Nobody is signed in any more, so nothing rings.
  Future<void> forget();

  Future<void> ring(String callId, CallerName? who);

  /// Picked up, or calling. [since]: they hear each other from then on.
  Future<void> talk(String callId, CallerName? who, {DateTime? since});
  Future<void> mute(String callId, {required bool on});
  Future<void> end(String callId);

  /// Reads the notice of a call to somebody who answered where our page cannot show: on an iPhone with EDRAK not on the
  /// screen (rule R3). True when they heard all of it. False also when our page is there to ask.
  Future<bool> speakNotice(String callId, String text);

  /// Our page asked in the meantime.
  Future<void> hushNotice();

  /// The page of a call may lie over the lock of the phone, and no other page.
  Future<void> showCall();

  /// Before the page of the call closes. [ask]: the person goes on into the app, so the phone asks for its PIN.
  Future<void> leaveCall({required bool ask});

  /// Puts the app away without closing it.
  Future<void> hide();
}

final callPhoneProvider = Provider<CallPhone>(
  (_) => Config.fakeBackend ? const NoCallPhone() : _ThisPhone(),
);

/// With the fake back end only the page rings.
class NoCallPhone implements CallPhone {
  const NoCallPhone();

  static final _noAddress = ValueNotifier<String?>(null);

  @override
  Stream<(CallWish, String)> get wishes => const Stream.empty();

  @override
  ValueListenable<bool>? get sound => null;

  @override
  ValueListenable<String?> get address => _noAddress;

  @override
  Future<void> know(String server, Map<String, CallerName> names) async {}

  @override
  Future<void> forget() async {}

  @override
  Future<void> ring(String callId, CallerName? who) async {}

  @override
  Future<void> talk(String callId, CallerName? who, {DateTime? since}) async {}

  @override
  Future<void> mute(String callId, {required bool on}) async {}

  @override
  Future<void> end(String callId) async {}

  @override
  Future<bool> speakNotice(String callId, String text) async => false;

  @override
  Future<void> hushNotice() async {}

  @override
  Future<void> showCall() async {}

  @override
  Future<void> leaveCall({required bool ask}) async {}

  @override
  Future<void> hide() async {}
}

class _ThisPhone implements CallPhone {
  // They live as long as the app.
  final _wishes = Wishes();
  final _sound = ValueNotifier(false);
  final _address = ValueNotifier<String?>(null);
  bool _listens = false;

  static bool get _isApple => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  ValueListenable<bool>? get sound => _isApple ? _sound : null;

  @override
  ValueListenable<String?> get address => _address;

  @override
  Stream<(CallWish, String)> get wishes {
    if (!_listens) {
      _listens = true;
      unawaited(_listen());
    }
    return _wishes.stream;
  }

  Future<void> _listen() => _quietly(() async {
    final answered = await PhoneCalls.listen(
      (what, callId) {
        final wish = CallWish.values.asNameMap()[what];
        if (wish != null) _wishes.add((wish, callId));
      },
      onSound: ({required on}) => _sound.value = on,
      onAddress: (address) => _address.value = address,
    );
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
    () => PhoneCalls.know({
      'server': server,
      'names': {
        for (final MapEntry(:key, :value) in names.entries)
          key: {'name': value.name, 'saved': value.saved},
      },
    }),
  );

  @override
  Future<void> forget() => _quietly(PhoneCalls.forget);

  @override
  Future<void> ring(String callId, CallerName? who) => _quietly(
    () => PhoneCalls.ring(callId, name: who?.name, saved: who?.saved ?? true),
  );

  @override
  Future<void> talk(String callId, CallerName? who, {DateTime? since}) =>
      _quietly(() => PhoneCalls.talk(callId, name: who?.name, since: since));

  @override
  Future<void> mute(String callId, {required bool on}) async {
    if (_isApple) await _quietly(() => PhoneCalls.mute(callId, on: on));
  }

  @override
  Future<void> end(String callId) => _quietly(() => PhoneCalls.end(callId));

  @override
  Future<bool> speakNotice(String callId, String text) async {
    var heard = false;
    if (_isApple) {
      await _quietly(() async => heard = await PhoneCalls.speak(callId, text));
    }
    return heard;
  }

  @override
  Future<void> hushNotice() async {
    if (_isApple) await _quietly(PhoneCalls.hush);
  }

  @override
  Future<void> showCall() => _quietly(PhoneCalls.showCall);

  @override
  Future<void> leaveCall({required bool ask}) =>
      _quietly(() => PhoneCalls.leaveCall(ask: ask));

  @override
  Future<void> hide() => _quietly(PhoneCalls.hide);
}
