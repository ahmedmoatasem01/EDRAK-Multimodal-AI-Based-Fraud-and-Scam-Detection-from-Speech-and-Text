import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/platform/note_speaker.dart';

enum NoteProblem { offline, other }

/// Which voice note plays, and how far it is.
class NotePlay {
  const NotePlay({
    this.noteId,
    this.playing = false,
    this.at = Duration.zero,
    this.problem,
  });

  final String? noteId;
  final bool playing;
  final Duration at;

  /// Why it did not play.
  final NoteProblem? problem;
}

final notePlayerProvider = NotifierProvider<NotePlayer, NotePlay>(
  NotePlayer.new,
);

/// One voice note at a time.
class NotePlayer extends Notifier<NotePlay> {
  static const _step = Duration(milliseconds: 100);

  Timer? _timer;
  int _turn = 0;
  NoteSpeaker? _speaker;

  @override
  NotePlay build() {
    _speaker = ref.watch(noteSpeakerProvider);
    ref
      ..watch(backendProvider)
      ..listen(storeProvider.select((data) => data.call?.number), (_, call) {
        if (call != null) stop();
      })
      ..onDispose(_halt);
    return const NotePlay();
  }

  /// [sound]: it is not sent yet, so only the caller has it.
  Future<void> toggle(VoiceNote note, {Uint8List? sound}) async {
    final same = state.noteId == note.noteId;
    final wasPlaying = same && state.playing;
    _halt();
    if (wasPlaying) {
      state = NotePlay(noteId: note.noteId, at: state.at);
      return;
    }
    final turn = _turn;
    final from = same ? state.at : Duration.zero;
    state = NotePlay(noteId: note.noteId, at: from, playing: true);
    final speaker = _speaker;
    var audio = sound;
    // Silence needs no second look.
    if (audio == null && !(same && speaker == null)) {
      try {
        audio = await ref.read(storeProvider.notifier).soundOf(note.noteId);
      } on Exception catch (error) {
        if (error is! OfflineException && error is! BackendException) rethrow;
        _failed(
          turn,
          error is OfflineException ? NoteProblem.offline : NoteProblem.other,
        );
        return;
      }
      // Another note, or a pause, came first.
      if (turn != _turn) return;
    }
    if (speaker == null) return _silent(note, turn);
    final plays = await speaker.start(
      audio!,
      from: from,
      at: (at) {
        if (turn == _turn) {
          state = NotePlay(noteId: note.noteId, playing: true, at: at);
        }
      },
      end: () {
        if (turn == _turn) stop();
      },
    );
    if (!plays) _failed(turn, NoteProblem.other);
  }

  void _failed(int turn, NoteProblem problem) {
    if (turn == _turn) state = NotePlay(problem: problem);
  }

  void _silent(VoiceNote note, int turn) {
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
    _halt();
    state = const NotePlay();
  }

  void _halt() {
    _turn++;
    _timer?.cancel();
    unawaited(_speaker?.stop());
  }
}
