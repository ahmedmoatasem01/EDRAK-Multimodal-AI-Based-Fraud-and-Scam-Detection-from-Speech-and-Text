import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../tokens.dart';
import '../typography.dart';
import 'marked_text.dart';
import 'press.dart';

enum EdrakMessageState { sending, sent, read, failed }

/// The place, the width and the line under a message. Text and voice use it.
class EdrakBubbleFrame extends StatelessWidget {
  const EdrakBubbleFrame({
    required this.mine,
    required this.padding,
    required this.child,
    this.state,
    this.notChecked = false,
    this.onRetry,
    super.key,
  });

  final bool mine;
  final EdgeInsets padding;
  final Widget child;
  final EdrakMessageState? state;

  /// EDRAK could not check this message (rule R10).
  final bool notChecked;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final failed = state == EdrakMessageState.failed;
    final note = switch (state) {
      EdrakMessageState.sending => Texts.sending,
      _ when notChecked => Texts.notChecked,
      _ => null,
    };
    final noteStyle = EdrakType.labelSmall400.copyWith(
      color: EdrakColours.ink2,
    );
    return LayoutBuilder(
      builder: (context, box) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        heightFactor: 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Container(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .82),
              padding: padding,
              decoration: BoxDecoration(
                color: mine ? EdrakColours.ownBg : EdrakColours.inBg,
                borderRadius: mine
                    ? EdrakRadius.bubbleMine
                    : EdrakRadius.bubbleTheirs,
              ),
              child: Semantics(label: mine ? Texts.you : null, child: child),
            ),
            if (failed)
              EdrakPress(
                onTap: onRetry,
                child: Text(
                  Texts.notSent,
                  style: EdrakType.labelSmall500.copyWith(
                    color: EdrakColours.warnText,
                  ),
                ),
              )
            else if (note != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                child: Text(note, style: noteStyle),
              ),
          ],
        ),
      ),
    );
  }
}

class EdrakBubble extends StatelessWidget {
  const EdrakBubble(
    this.text, {
    required this.time,
    this.mine = false,
    this.state,
    this.marks = const [],
    this.links = const [],
    this.notChecked = false,
    this.onRetry,
    super.key,
  });

  final String text;
  final String time;
  final bool mine;

  /// Only for own messages.
  final EdrakMessageState? state;

  /// The words that EDRAK marked.
  final List<TextRange> marks;
  final List<EdrakLink> links;
  final bool notChecked;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EdrakBubbleFrame(
    mine: mine,
    state: state,
    notChecked: notChecked,
    onRetry: onRetry,
    padding: EdrakSpace.bubble,
    child: IntrinsicWidth(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: marks.isEmpty ? null : Texts.markedWords,
            child: EdrakMarkedText(
              text,
              marks: marks,
              links: links,
              style: EdrakType.body400.copyWith(
                color: mine ? EdrakColours.ownInk : EdrakColours.inInk,
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                time,
                style: EdrakType.labelSmall400.copyWith(
                  color: mine ? EdrakColours.ownMeta : EdrakColours.inMeta,
                ),
              ),
              if (mine) EdrakTicks(state),
            ],
          ),
        ],
      ),
    ),
  );
}

/// One tick when it was sent, two when it was read.
class EdrakTicks extends StatelessWidget {
  const EdrakTicks(this.state, {super.key});

  final EdrakMessageState? state;

  @override
  Widget build(BuildContext context) {
    final icon = switch (state) {
      EdrakMessageState.sent => (EdrakIcons.sent, Texts.sent),
      EdrakMessageState.read => (EdrakIcons.read, Texts.read),
      _ => null,
    };
    if (icon == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: EdrakIcon(
        icon.$1,
        size: 16,
        color: EdrakColours.tick,
        label: icon.$2,
      ),
    );
  }
}
