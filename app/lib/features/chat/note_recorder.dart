import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/platform/note_microphone.dart';
import 'package:edrak/platform/phone_access.dart';

/// The voice note that is being made. It belongs to one chat.
class NoteDraft {
  const NoteDraft(this.chatId, {this.length = Duration.zero, this.sound});

  final String chatId;
  final Duration length;

  /// Null while it records.
  final Uint8List? sound;

  bool get recording => sound == null;
  double get seconds => length.inMilliseconds / 1000;

  /// A tap by accident is not a voice note.
  bool get longEnough => length >= NoteRecorder.shortest;
}

enum RecordStart { recording, refused, failed }

final noteRecorderProvider = NotifierProvider<NoteRecorder, NoteDraft?>(
  NoteRecorder.new,
);

class NoteRecorder extends Notifier<NoteDraft?> {
  static const longest = Duration(minutes: 5);
  static const shortest = Duration(seconds: 1);
  static const _step = Duration(milliseconds: 100);

  Timer? _timer;
  bool _starting = false;

  /// The microphone is on.
  bool _listening = false;
  int _turn = 0;
  late NoteMicrophone _microphone;

  @override
  NoteDraft? build() {
    _microphone = ref.watch(noteMicrophoneProvider);
    ref
      // The next account must not find it.
      ..watch(accountHereProvider)
      // The call takes the microphone (rule R4). What was said so far stays.
      ..listen(storeProvider.select((data) => data.call?.number), (_, call) {
        if (call != null) unawaited(stop());
      })
      ..onDispose(() {
        _turn++;
        _timer?.cancel();
        if (_listening) unawaited(_microphone.cancel());
        _listening = false;
      });
    return null;
  }

  Future<RecordStart> start(String chatId) async {
    if (_starting || state != null) return RecordStart.failed;
    _starting = true;
    final turn = _turn;
    final microphone = _microphone;
    try {
      final phone = ref.read(phoneAccessProvider);
      var access = await phone.state(Access.microphone);
      if (access == AccessState.ask) {
        access = await phone.ask(Access.microphone);
      }
      if (access != AccessState.on) return RecordStart.refused;
      if (turn != _turn || _inCall) return RecordStart.failed;
      if (!await microphone.start()) return RecordStart.failed;
      if (turn != _turn || _inCall) {
        await microphone.cancel();
        return RecordStart.failed;
      }
      _listening = true;
      state = NoteDraft(chatId);
      final now = ref.read(clockProvider);
      final from = now();
      _timer = Timer.periodic(_step, (_) {
        final length = now().difference(from);
        if (length >= longest) {
          state = NoteDraft(chatId, length: longest);
          unawaited(stop());
        } else {
          state = NoteDraft(chatId, length: length);
        }
      });
      return RecordStart.recording;
    } finally {
      _starting = false;
    }
  }

  bool get _inCall {
    final call = ref.read(storeProvider).call;
    return call != null && !call.over;
  }

  /// Ends the recording and keeps it, so that it can be heard and sent.
  Future<void> stop() async {
    final draft = state;
    if (draft == null || !draft.recording || !(_timer?.isActive ?? false)) {
      return;
    }
    _timer!.cancel();
    _listening = false;
    final sound = await _microphone.stop();
    if (!ref.mounted || !identical(state, draft)) return;
    state = draft.longEnough && sound != null
        ? NoteDraft(draft.chatId, length: draft.length, sound: sound)
        : null;
  }

  Future<void> cancel() async {
    final draft = state;
    if (draft == null) return;
    _timer?.cancel();
    state = null;
    _listening = false;
    if (draft.recording) await _microphone.cancel();
  }

  Future<void> send() async {
    if (!(state?.longEnough ?? false)) return;
    await stop();
    final draft = state;
    if (!ref.mounted || draft == null || draft.recording) return;
    state = null;
    ref
        .read(storeProvider.notifier)
        .sendNote(draft.chatId, draft.seconds, draft.sound!);
  }

  /// The page of the chat is gone, and with it the only place that shows this note.
  void leave(String chatId) {
    if (ref.mounted && state?.chatId == chatId) unawaited(cancel());
  }
}
