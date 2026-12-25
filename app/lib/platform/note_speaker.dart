import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audio_session/audio_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import 'package:edrak/config.dart';
import 'package:edrak/platform/sound_files.dart';

/// Plays one voice note at a time.
abstract interface class NoteSpeaker {
  /// False when the phone cannot play it. [at] says how far it is, and [end] comes once, when it is over by itself.
  Future<bool> start(
    Uint8List sound, {
    required Duration from,
    required void Function(Duration at) at,
    required void Function() end,
  });

  Future<void> stop();
}

/// Null with the fake back end: its notes are silent, and only the time runs.
final noteSpeakerProvider = Provider<NoteSpeaker?>((ref) {
  if (Config.fakeBackend) return null;
  final speaker = _PhoneSpeaker(ref.watch(soundFilesProvider));
  ref.onDispose(speaker.close);
  return speaker;
});

class _PhoneSpeaker implements NoteSpeaker {
  _PhoneSpeaker(this._files);

  final SoundFiles _files;
  AudioPlayer? _player;
  File? _file;
  int _turn = 0;
  final _listening = <StreamSubscription<Object?>>[];

  Future<AudioPlayer> _open() async {
    if (_player case final player?) return player;
    // Speech, also when an iPhone is switched to silent: somebody tapped on it.
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.speech());
    return _player ??= AudioPlayer();
  }

  @override
  Future<bool> start(
    Uint8List sound, {
    required Duration from,
    required void Function(Duration at) at,
    required void Function() end,
  }) async {
    await stop();
    final turn = _turn;
    final file = await _files.next();
    try {
      await file.writeAsBytes(sound, flush: true);
      final player = await _open();
      if (turn != _turn) return false;
      _file = file;
      await player.setFilePath(file.path, initialPosition: from);
      if (turn != _turn) return false;
      _listening
        ..add(player.positionStream.listen(at))
        ..add(
          player.processingStateStream.listen((state) {
            if (state != ProcessingState.completed) return;
            unawaited(stop());
            end();
          }),
        );
      // It ends with the sound, not with the start.
      unawaited(player.play());
      return true;
    } on Exception {
      return false;
    } finally {
      if (turn != _turn || _listening.isEmpty) await _files.remove(file);
    }
  }

  @override
  Future<void> stop() async {
    _turn++;
    for (final one in _listening) {
      unawaited(one.cancel());
    }
    _listening.clear();
    final file = _file;
    _file = null;
    await _player?.stop();
    if (file != null) await _files.remove(file);
  }

  Future<void> close() async {
    await stop();
    await _player?.dispose();
  }
}
