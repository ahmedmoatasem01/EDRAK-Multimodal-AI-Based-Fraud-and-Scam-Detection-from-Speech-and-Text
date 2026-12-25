import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Records one voice note at a time.
abstract interface class NoteMicrophone {
  /// False when it cannot record now, for example because another app uses the microphone.
  Future<bool> start();

  /// The sound since [start].
  Future<Uint8List> stop();

  /// Forgets the sound.
  Future<void> cancel();
}

final noteMicrophoneProvider = Provider<NoteMicrophone>(
  (_) => const _NoMicrophoneYet(),
);

/// Task 5.6 puts the real one here, together with the encrypted place for the sound. Until then nothing listens and a
/// note is silent, as the notes of the fake back end are.
class _NoMicrophoneYet implements NoteMicrophone {
  const _NoMicrophoneYet();

  @override
  Future<bool> start() async => true;

  @override
  Future<Uint8List> stop() async => Uint8List(0);

  @override
  Future<void> cancel() async {}
}
