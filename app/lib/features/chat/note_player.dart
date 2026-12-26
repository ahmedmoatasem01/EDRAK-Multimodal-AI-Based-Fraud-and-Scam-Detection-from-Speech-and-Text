import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/repositories/backend.dart';

/// Which voice note plays, and how far it is.
class NotePlay {
  const NotePlay({
    this.noteId,
    this.playing = false,
    this.at = Duration.zero,
    this.failed = false,
  });

  final String? noteId;
  final bool playing;
  final Duration at;

  /// The sound could not be fetched.
  final bool failed;
}

final notePlayerProvider = NotifierProvider<NotePlayer, NotePlay>(
  NotePlayer.new,
);

/// One voice note at a time. The sound itself comes with task 5.6: the notes of the fake back end are silent, so until
/// then only the time runs.
class NotePlayer extends Notifier<NotePlay> {
  static const _step = Duration(milliseconds: 100);

  Timer? _timer;

  @override
  NotePlay build() {
    ref
      ..watch(backendProvider)
      ..listen(storeProvider.select((data) => data.call?.number), (_, call) {
        if (call != null) stop();
      })
      ..onDispose(() => _timer?.cancel());
    return const NotePlay();
  }

  /// [here]: the sound is on this phone already.
  Future<void> toggle(VoiceNote note, {bool here = false}) async {
    final same = state.noteId == note.noteId;
    if (same && state.playing) {
      _timer?.cancel();
      state = NotePlay(noteId: note.noteId, at: state.at);
      return;
    }
    _timer?.cancel();
    final from = same ? state.at : Duration.zero;
    state = NotePlay(noteId: note.noteId, at: from, playing: true);
    if (!same && !here) {
      try {
        await ref.read(backendProvider).noteAudio(note.noteId);
      } on Exception catch (error) {
        if (error is! OfflineException && error is! BackendException) rethrow;
        if (ref.mounted && state.noteId == note.noteId) {
          state = const NotePlay(failed: true);
        }
        return;
      }
      // Another note, or a pause, came first.
      if (!ref.mounted || state.noteId != note.noteId || !state.playing) return;
    }
    final length = Duration(milliseconds: (note.durationS * 1000).round());
    _timer = Timer.periodic(_step, (timer) {
      final at = state.at + _step;
      if (at >= length) {
        timer.cancel();
        state = const NotePlay();
      } else {
        state = NotePlay(noteId: note.noteId, playing: true, at: at);
      }
    });
  }

  void stop() {
    _timer?.cancel();
    state = const NotePlay();
  }
}
