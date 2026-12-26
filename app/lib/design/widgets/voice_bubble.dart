import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';
import 'bubble.dart';
import 'listening_bars.dart';
import 'press.dart';

class EdrakVoiceBubble extends StatelessWidget {
  const EdrakVoiceBubble({
    required this.bars,
    required this.duration,
    required this.onPlay,
    this.marked,
    this.mine = false,
    this.state,
    this.playing = false,
    this.played = 0,
    this.notChecked = false,
    this.onRetry,
    super.key,
  });

  /// How loud each part is, from 0 to 1.
  final List<double> bars;

  /// The bars of the part that EDRAK marked: first and last + 1.
  final (int, int)? marked;

  /// What is left, or the whole length: "0:14".
  final String duration;

  /// Plays or pauses. Null while a call is running (rule R4).
  final VoidCallback? onPlay;
  final bool mine;
  final EdrakMessageState? state;
  final bool playing;

  /// The part that was already played, from 0 to 1.
  final double played;
  final bool notChecked;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EdrakBubbleFrame(
    mine: mine,
    state: state,
    notChecked: notChecked,
    onRetry: onRetry,
    padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        EdrakPress(
          onTap: onPlay,
          label: playing ? Texts.pauseVoiceNote : Texts.playVoiceNote,
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: mine ? EdrakColours.heroChip : EdrakColours.vnBtn,
            ),
            child: EdrakIcon(
              playing ? EdrakIcons.pause : EdrakIcons.play,
              size: 16,
              color: mine ? EdrakColours.ownInk : EdrakColours.inInk,
            ),
          ),
        ),
        const SizedBox(width: EdrakSpace.s6),
        Flexible(
          child: Semantics(
            label: Texts.voiceNote(marked: marked != null),
            child: EdrakNoteBars(
              bars,
              marked: marked,
              played: played,
              moves: playing,
              rest: mine ? EdrakColours.ownPh : EdrakColours.vnBar,
              done: mine ? EdrakColours.ownInk : EdrakColours.inInk,
            ),
          ),
        ),
        const SizedBox(width: EdrakSpace.s8),
        Text(
          duration,
          style: EdrakType.labelSmall400.copyWith(
            color: mine ? EdrakColours.ownMeta : EdrakColours.ink2,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (mine) EdrakTicks(state),
      ],
    ),
  );
}

/// How loud a voice note is. While it plays or records the bars move.
class EdrakNoteBars extends StatelessWidget {
  const EdrakNoteBars(
    this.bars, {
    required this.moves,
    required this.rest,
    required this.done,
    this.marked,
    this.played = 0,
    super.key,
  });

  final List<double> bars;
  final bool moves;
  final Color rest;

  /// The part that was already played.
  final Color done;
  final (int, int)? marked;
  final double played;

  @override
  Widget build(BuildContext context) => moves
      ? EdrakRepeat(
          duration: EdrakMotions.voiceBars.duration * 2,
          builder: (context, value) =>
              _paint(reduceMotionOf(context) ? null : value),
        )
      : _paint(null);

  Widget _paint(double? wave) => CustomPaint(
    size: Size(bars.length * 5 - 2, 26),
    painter: _Wave(
      bars: bars,
      marked: marked,
      played: played,
      wave: wave,
      rest: rest,
      done: done,
    ),
  );
}

class _Wave extends CustomPainter {
  const _Wave({
    required this.bars,
    required this.marked,
    required this.played,
    required this.wave,
    required this.rest,
    required this.done,
  });

  final List<double> bars;
  final (int, int)? marked;
  final double played;

  /// Null: the bars stand still.
  final double? wave;
  final Color rest;
  final Color done;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / (bars.length - .4);
    for (final (i, loud) in bars.indexed) {
      final (first, end) = marked ?? (0, 0);
      final wave = this.wave;
      final move = wave == null ? 1.0 : .7 + .3 * edrakWave(wave, i * .13);
      final height = (size.height * loud * move).clamp(3.0, size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            i * step,
            (size.height - height) / 2,
            step * .6,
            height,
          ),
          const Radius.circular(2),
        ),
        Paint()
          ..color = switch (i) {
            _ when i >= first && i < end => EdrakColours.ev,
            _ when (i + 1) / bars.length <= played => done,
            _ => rest,
          },
      );
    }
  }

  @override
  bool shouldRepaint(_Wave old) =>
      old.wave != wave ||
      old.played != played ||
      old.bars != bars ||
      old.marked != marked;
}
