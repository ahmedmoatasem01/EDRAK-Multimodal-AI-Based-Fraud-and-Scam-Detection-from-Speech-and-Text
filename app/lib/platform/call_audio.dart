// The way of the call library to work with Apple's call page. Its version is fixed in pubspec.yaml, so it cannot change
// without notice.
// ignore_for_file: experimental_member_use
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';

import 'package:edrak/config.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/platform/call_phone.dart';
import 'package:edrak/platform/phone_access.dart';

/// What happened to the sound of a running call.
enum CallSound { flows, breaks, lost }

/// It could not get into the call. A second try can help.
class NoSound implements Exception {
  const NoSound();
}

/// The sound of a call, both ways. There is never more than one.
abstract interface class CallAudio {
  /// It knows itself when the sound breaks. Without that, a break of the connection to the server is a break of the call.
  bool get tellsBreaks;

  /// Whether this phone lets EDRAK listen. Asks the person when nobody has asked yet. The microphone stays off.
  Future<bool> mayListen();

  /// Opens the microphone and the way to the other person. [onChange] hears of it until [leave]; after
  /// [CallSound.lost] nothing comes back by itself. Throws [NoSound].
  Future<void> join(
    CallAccess access, {
    required bool muted,
    required bool speaker,
    required void Function(CallSound sound) onChange,
  });

  /// Nobody hears this phone any more. It still hears the other person.
  Future<void> mute({required bool on});

  /// The loudspeaker instead of the one at the ear.
  Future<void> speaker({required bool on});

  Future<void> leave();
}

/// With the fake back end nobody says anything.
final callAudioProvider = Provider<CallAudio>((ref) {
  if (Config.fakeBackend) return const _SilentCall();
  final audio = LiveKitCall(
    ref.watch(phoneAccessProvider),
    ref.watch(callPhoneProvider).sound,
  );
  ref.onDispose(() => unawaited(audio.leave()));
  return audio;
});

class _SilentCall implements CallAudio {
  const _SilentCall();

  @override
  bool get tellsBreaks => false;

  @override
  Future<bool> mayListen() async => true;

  @override
  Future<void> join(
    CallAccess access, {
    required bool muted,
    required bool speaker,
    required void Function(CallSound sound) onChange,
  }) async {}

  @override
  Future<void> mute({required bool on}) async {}

  @override
  Future<void> speaker({required bool on}) async {}

  @override
  Future<void> leave() async {}
}

class LiveKitCall implements CallAudio {
  LiveKitCall(this._phone, [this._turn]);

  final PhoneAccess _phone;

  /// On an iPhone: whether the call may use the sound now. Null: always.
  final ValueListenable<bool>? _turn;
  bool _follows = false;
  Room? _room;

  /// For the device tests, which measure the sound.
  @visibleForTesting
  Room? get room => _room;

  /// One step after the other: leaving while it still joins would leave the microphone on.
  Future<void> _last = Future.value();

  @override
  bool get tellsBreaks => true;

  @override
  Future<bool> mayListen() async {
    var access = await _phone.state(Access.microphone);
    if (access == AccessState.ask) access = await _phone.ask(Access.microphone);
    return access == AccessState.on;
  }

  /// Apple says when a call gets the sound, and only then microphone and speaker may start. Until then the room waits
  /// with both.
  Future<void> _waitForTurn(ValueListenable<bool> turn) async {
    if (!_follows) {
      _follows = true;
      await LiveKitClient.initialize();
      await AudioManager.instance.setAudioSessionManagementMode(
        AudioSessionManagementMode.externalCallSystem,
      );
      turn.addListener(() => unawaited(_giveTurn(turn).onError((_, _) {})));
    }
    await _giveTurn(turn);
  }

  static Future<void> _giveTurn(ValueListenable<bool> turn) =>
      AudioManager.instance.setEngineAvailability(
        turn.value
            ? AudioEngineAvailability.defaultAvailability
            : AudioEngineAvailability.none,
      );

  Future<void> _next(Future<void> Function() step) {
    final work = _last.then((_) => step());
    // Whoever asked for this step hears of its error. The next step goes on.
    _last = work.catchError((Object _) {});
    return work;
  }

  @override
  Future<void> join(
    CallAccess access, {
    required bool muted,
    required bool speaker,
    required void Function(CallSound sound) onChange,
  }) => _next(() async {
    await _close();
    // Its lines can hold the address of the room and the token.
    setLoggingLevel(LoggerLevel.kOFF);
    final room = Room();
    void tell(CallSound sound) {
      if (identical(_room, room)) onChange(sound);
    }

    room.createListener()
      ..on<RoomReconnectingEvent>((_) => tell(CallSound.breaks))
      ..on<RoomReconnectedEvent>((_) => tell(CallSound.flows))
      ..on<RoomDisconnectedEvent>((_) => tell(CallSound.lost));
    try {
      if (Config.needsTls && !Config.hasTls(access.livekitUrl)) {
        throw const NoSound();
      }
      if (_turn case final turn?) await _waitForTurn(turn);
      // First the ear, so that nothing private comes out of the loudspeaker for a moment.
      await _speaker(on: speaker);
      await room.connect(access.livekitUrl, access.livekitToken);
      if (!muted) await room.localParticipant!.setMicrophoneEnabled(true);
      _room = room;
    } on Object {
      await _leave(room);
      throw const NoSound();
    }
  });

  @override
  Future<void> mute({required bool on}) => _next(() async {
    await _room?.localParticipant?.setMicrophoneEnabled(!on);
  });

  @override
  Future<void> speaker({required bool on}) => _next(() async {
    if (_room != null) await _speaker(on: on);
  });

  @override
  Future<void> leave() => _next(_close);

  Future<void> _close() async {
    final room = _room;
    _room = null;
    if (room != null) await _leave(room);
  }

  /// Pressed, it wins over a headset. Otherwise a headset comes first, and then the one at the ear.
  static Future<void> _speaker({required bool on}) =>
      AudioManager.instance.setSpeakerOutputPreferred(on, force: on);

  static Future<void> _leave(Room room) async {
    try {
      await room.disconnect();
    } on Object {
      // The network is gone. What follows stops the microphone in any case.
    }
    await room.dispose();
  }
}
