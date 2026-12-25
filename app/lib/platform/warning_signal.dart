import 'package:edrak_calls/edrak_calls.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The sound and the vibration of a new warning while the app is open. The phone's own sound for notifications, so its
/// volume and its silent mode count.
abstract interface class WarningSignal {
  Future<void> give({required bool sound, required bool vibrate});
}

final warningSignalProvider = Provider<WarningSignal>(
  (_) => const _ThisPhone(),
);

class _ThisPhone implements WarningSignal {
  const _ThisPhone();

  /// The other side is `MainActivity.kt`.
  static const _channel = MethodChannel('edrak/phone');

  @override
  Future<void> give({required bool sound, required bool vibrate}) async {
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await AppleWarning.give(sound: sound, vibrate: vibrate);
      } else {
        await _channel.invokeMethod<void>('warn', {
          'sound': sound,
          'vibrate': vibrate,
        });
      }
    } on Exception {
      // The card stands on the screen anyway.
    }
  }
}
