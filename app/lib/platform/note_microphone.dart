import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import 'package:edrak/config.dart';
import 'package:edrak/platform/sound_files.dart';

/// Records one voice note at a time.
abstract interface class NoteMicrophone {
  /// It records right now, so every sound of the phone gets into the voice note.
  bool get listens;

  /// False when it cannot record now, for example because another app uses the microphone.
  Future<bool> start();

  /// The sound since [start]. Null when nothing was recorded.
  Future<Uint8List?> stop();

  /// Forgets the sound.
  Future<void> cancel();
}

/// With the fake back end nothing listens and a note is silent.
final noteMicrophoneProvider = Provider<NoteMicrophone>((ref) {
  if (Config.fakeBackend) return const _SilentMicrophone();
  return _PhoneMicrophone(ref.watch(soundFilesProvider));
});

class _SilentMicrophone implements NoteMicrophone {
  const _SilentMicrophone();

  @override
  bool get listens => false;

  @override
  Future<bool> start() async => true;

  @override
  Future<Uint8List> stop() async => Uint8List(0);

  @override
  Future<void> cancel() async {}
}

class _PhoneMicrophone implements NoteMicrophone {
  _PhoneMicrophone(this._files);

  /// Good for speech, and what speech models listen to. Five minutes are a little more than a megabyte.
  static const _speech = RecordConfig(
    numChannels: 1,
    sampleRate: 16000,
    bitRate: 32000,
  );

  final SoundFiles _files;
  late final _recorder = AudioRecorder();
  File? _file;

  @override
  bool get listens => _file != null;

  @override
  Future<bool> start() async {
    final file = _file = await _files.next();
    try {
      await _recorder.start(_speech, path: file.path);
      return true;
    } on Exception {
      _file = null;
      await _files.remove(file);
      return false;
    }
  }

  @override
  Future<Uint8List?> stop() async {
    final file = _file;
    if (file == null) return null;
    _file = null;
    try {
      await _recorder.stop();
      final sound = await file.readAsBytes();
      return sound.isEmpty ? null : sound;
    } on Exception {
      return null;
    } finally {
      await _files.remove(file);
    }
  }

  @override
  Future<void> cancel() async {
    final file = _file;
    if (file == null) return;
    _file = null;
    try {
      await _recorder.cancel();
    } on Exception {
      // It had stopped by itself.
    } finally {
      await _files.remove(file);
    }
  }
}
