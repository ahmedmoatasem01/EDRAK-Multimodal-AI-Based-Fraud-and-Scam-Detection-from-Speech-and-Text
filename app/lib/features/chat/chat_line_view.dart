import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/design/widgets/bubble.dart';
import 'package:edrak/design/widgets/voice_bubble.dart';
import 'package:edrak/features/chat/note_player.dart';
import 'package:edrak/features/shell/times.dart';

/// The bars of the approved picture. The app cannot see the sound before it has it (5.6), so all notes look like this.
const _bars = [
  8, 14, 20, 12, 22, 16, 10, 18, 24, 14, 9, //
  16, 20, 12, 8, 15, 19, 11, 7, 13, 17, 10,
];

class ChatLineView extends ConsumerWidget {
  const ChatLineView({required this.chat, required this.line, super.key});

  final Chat chat;
  final ChatLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = switch (line.state) {
      _ when !line.mine => null,
      LineState.sending => EdrakMessageState.sending,
      LineState.failed => EdrakMessageState.failed,
      LineState.sent when (line.seq ?? 0) <= chat.readUpTo =>
        EdrakMessageState.read,
      LineState.sent => EdrakMessageState.sent,
    };
    final notChecked = chat.checkOf(line) == CheckState.notChecked;
    void again() =>
        ref.read(storeProvider.notifier).sendAgain(chat.id, line.id);

    final note = line.note;
    if (note == null) {
      return EdrakBubble(
        line.text!,
        time: clockTime(context, line.at),
        mine: line.mine,
        state: state,
        notChecked: notChecked,
        onRetry: again,
      );
    }
    final play = ref.watch(
      notePlayerProvider.select(
        (play) => play.noteId == note.noteId ? play : null,
      ),
    );
    final seconds = (play?.at.inMilliseconds ?? 0) / 1000;
    return EdrakVoiceBubble(
      bars: [for (final bar in _bars) bar / 26],
      duration: lengthOf(note.durationS - seconds),
      mine: line.mine,
      state: state,
      notChecked: notChecked,
      playing: play?.playing ?? false,
      played: note.durationS <= 0 ? 0 : seconds / note.durationS,
      onPlay: () => ref.read(notePlayerProvider.notifier).toggle(note),
      onRetry: again,
    );
  }
}
