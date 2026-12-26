import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../tokens.dart';
import '../typography.dart';
import 'press.dart';

/// "Today" between the messages.
class EdrakDayChip extends StatelessWidget {
  const EdrakDayChip(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => _Pill(
    minHeight: 26,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    ground: EdrakColours.dayBg,
    line: EdrakColours.fieldLine,
    child: Text(
      text,
      style: EdrakType.labelSmall400.copyWith(color: EdrakColours.ink2),
    ),
  );
}

/// A quiet yellow note between the messages, up to two lines.
class EdrakCautionPill extends StatelessWidget {
  const EdrakCautionPill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: _Pill(
      minHeight: 34,
      padding: const EdgeInsets.fromLTRB(10, 7, 14, 7),
      ground: EdrakColours.cautionBg,
      line: EdrakColours.cautionLine,
      child: _MarkAndText(
        icon: 15,
        iconColour: EdrakColours.caution,
        gap: 8,
        text: Text(
          text,
          style: EdrakType.label400.copyWith(
            color: EdrakColours.cautionNoteInk,
          ),
        ),
      ),
    ),
  );
}

/// "Looks like a code. Hold to send."
class EdrakCodeHint extends StatelessWidget {
  const EdrakCodeHint({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: _Pill(
      minHeight: 32,
      padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
      ground: EdrakColours.wpill,
      line: EdrakColours.wpillLine,
      child: _MarkAndText(
        icon: 14,
        iconColour: EdrakColours.wpillIcon,
        gap: 6,
        text: Text(
          Texts.looksLikeCode,
          style: EdrakType.label400.copyWith(color: EdrakColours.hintInk),
        ),
      ),
    ),
  );
}

/// What stays of a warning after it was hidden. A tap shows it again.
class EdrakWarningPill extends StatelessWidget {
  const EdrakWarningPill(
    this.text, {
    required this.onShow,
    this.inCall = false,
    super.key,
  });

  final String text;
  final VoidCallback onShow;
  final bool inCall;

  @override
  Widget build(BuildContext context) => EdrakPress(
    onTap: onShow,
    child: _Pill(
      minHeight: EdrakTouch.minTarget,
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      ground: inCall ? EdrakColours.cwPill : EdrakColours.wpill,
      line: inCall ? EdrakColours.cwPillLine : EdrakColours.wpillLine,
      child: Row(
        children: [
          EdrakIcon(
            EdrakIcons.mark,
            size: 18,
            color: inCall ? EdrakColours.cwPillIcon : EdrakColours.wpillIcon,
          ),
          const SizedBox(width: EdrakSpace.s10),
          Expanded(
            child: Text(
              text,
              style: EdrakType.note500.copyWith(
                color: inCall ? EdrakColours.cwPillInk : EdrakColours.wpillInk,
              ),
            ),
          ),
          const SizedBox(width: EdrakSpace.s10),
          Text(
            Texts.show,
            style: EdrakType.note500.copyWith(
              fontWeight: FontWeight.w600,
              color: inCall ? EdrakColours.cwPillShow : EdrakColours.wpillShow,
            ),
          ),
        ],
      ),
    ),
  );
}

class _MarkAndText extends StatelessWidget {
  const _MarkAndText({
    required this.icon,
    required this.iconColour,
    required this.gap,
    required this.text,
  });

  final double icon;
  final Color iconColour;
  final double gap;
  final Widget text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      EdrakIcon(EdrakIcons.mark, size: icon, color: iconColour),
      SizedBox(width: gap),
      Flexible(child: text),
    ],
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.minHeight,
    required this.padding,
    required this.ground,
    required this.line,
    required this.child,
  });

  final double minHeight;
  final EdgeInsets padding;
  final Color ground;
  final Color line;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: minHeight),
    padding: padding,
    decoration: BoxDecoration(
      color: ground,
      border: Border.all(color: line),
      // Round ends with one line, and soft corners with two.
      borderRadius: BorderRadius.circular(EdrakRadius.tile),
    ),
    child: Center(widthFactor: 1, heightFactor: 1, child: child),
  );
}
