import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/design/widgets/bubble.dart';
import 'package:edrak/design/widgets/voice_bubble.dart';
import 'package:edrak/features/call/call_bar.dart';
import 'package:edrak/features/chat/chat_menus.dart';
import 'package:edrak/features/chat/link_sheet.dart';
import 'package:edrak/features/chat/links.dart';
import 'package:edrak/features/chat/note_player.dart';
import 'package:edrak/features/shell/times.dart';

/// The bars of the approved picture. The app cannot see the sound before it has it (5.6), so all notes look like this.
final noteBars = [for (final bar in _bars) bar / 26];
const _bars = [
  8, 14, 20, 12, 22, 16, 10, 18, 24, 14, 9, //
  16, 20, 12, 8, 15, 19, 11, 7, 13, 17, 10,
];

class ChatLineView extends ConsumerWidget {
  const ChatLineView({required this.chat, required this.line, super.key});

  final Chat chat;
  final ChatLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GestureDetector(
    onLongPress: messageMenu(context, chat, line),
    child: _bubble(context, ref),
  );

  Widget _bubble(BuildContext context, WidgetRef ref) {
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

    final marks = chat.marksOf(line);
    final note = line.note;
    if (note == null) {
      return EdrakBubble(
        line.text!,
        time: clockTime(context, line.at),
        mine: line.mine,
        state: state,
        marks: [
          for (final mark in marks)
            if (mark case Mark(:final start?, :final end?))
              TextRange(start: start, end: end),
        ],
        links: [
          for (final link in linksOf(chat, line))
            (
              range: TextRange(start: link.start, end: link.end),
              onTap: () => showLinkSheet(
                context,
                chatId: chat.id,
                lineId: line.id,
                link: link,
              ),
            ),
        ],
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
      bars: noteBars,
      duration: lengthOf(note.durationS - seconds),
      marked: markedBars(marks, note.durationS),
      mine: line.mine,
      state: state,
      notChecked: notChecked,
      playing: play?.playing ?? false,
      played: note.durationS <= 0 ? 0 : seconds / note.durationS,
      // Not while a call is running (rule R4).
      onPlay: CallBar.shows(ref)
          ? null
          : () => ref
                .read(notePlayerProvider.notifier)
                .toggle(
                  note,
                  here: ref.read(storeProvider.notifier).hasNote(note.noteId),
                ),
      onRetry: again,
    );
  }
}

/// From the first to the last marked second, at least one bar.
(int, int)? markedBars(List<Mark> marks, double length) {
  double? from;
  double? to;
  for (final mark in marks) {
    if (mark case Mark(:final fromS?, :final toS?)) {
      from = min(from ?? fromS, fromS);
      to = max(to ?? toS, toS);
    }
  }
  if (from == null || to == null || length <= 0) return null;
  final first = (from / length * _bars.length).floor().clamp(
    0,
    _bars.length - 1,
  );
  final end = (to / length * _bars.length).ceil().clamp(
    first + 1,
    _bars.length,
  );
  return (first, end);
}
