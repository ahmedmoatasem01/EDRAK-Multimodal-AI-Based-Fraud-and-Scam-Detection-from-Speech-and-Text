import 'package:edrak_calls/edrak_calls.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The sound and the vibration of a new warning while the app is open. The phone's own sound for notifications, so its
/// volume and its silent mode count.
abstract interface class WarningSignal {
  Future<void> give({required bool sound, required bool vibrate});

  /// While two people talk (rule R4). The tone is part of the sound of the call, so the other person does not hear it.
  /// When the app is not on the screen, the phone shows the two lines. [fill]: it is about this call, so its page may
  /// lie over the lock.
  Future<void> giveInCall(
    String callId, {
    required String title,
    required String line,
    required bool sound,
    required bool vibrate,
    required bool fill,
  });
}

final warningSignalProvider = Provider<WarningSignal>(
  (_) => const _ThisPhone(),
);

class _ThisPhone implements WarningSignal {
  const _ThisPhone();

  /// The other side is `MainActivity.kt`.
  static const _channel = MethodChannel('edrak/phone');

  @override
  Future<void> give({required bool sound, required bool vibrate}) => _quietly(
    () => defaultTargetPlatform == TargetPlatform.iOS
        ? AppleWarning.give(sound: sound, vibrate: vibrate)
        : _channel.invokeMethod<void>('warn', {
            'sound': sound,
            'vibrate': vibrate,
          }),
  );

  @override
  Future<void> giveInCall(
    String callId, {
    required String title,
    required String line,
    required bool sound,
    required bool vibrate,
    required bool fill,
  }) => _quietly(
    () => PhoneCalls.warn(
      callId,
      title: title,
      line: line,
      sound: sound,
      vibrate: vibrate,
      fill: fill,
    ),
  );

  static Future<void> _quietly(Future<void> Function() work) async {
    try {
      await work();
    } on Exception {
      // The card stands on the screen anyway.
    }
  }
}
