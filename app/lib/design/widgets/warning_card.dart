import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';
import 'enter.dart';
import 'pill_button.dart';
import 'press.dart';
import 'ring.dart';

/// The orange card. In a chat it grows from the message below the last one, in
/// a call it comes from the top.
class EdrakWarningCard extends StatelessWidget {
  const EdrakWarningCard({
    required this.title,
    required this.line,
    required this.first,
    required this.second,
    required this.onFirst,
    required this.onSecond,
    required this.onHide,
    this.onDetails,
    this.inCall = false,
    super.key,
  });

  final String title;
  final String line;
  final String first;
  final String second;
  final VoidCallback onFirst;
  final VoidCallback onSecond;
  final VoidCallback onHide;

  /// A tap on the text opens the details.
  final VoidCallback? onDetails;
  final bool inCall;

  @override
  Widget build(BuildContext context) => EdrakEnter(
    motion: EdrakMotions.cardIn,
    from: inCall ? -12 : 14,
    child: Semantics(
      container: true,
      explicitChildNodes: true,
      child: Container(
        decoration: BoxDecoration(
          color: inCall ? EdrakColours.cwCard : EdrakColours.wcard,
          border: Border.all(
            color: inCall ? EdrakColours.cwCardLine : EdrakColours.wcardLine,
          ),
          borderRadius: BorderRadius.circular(EdrakRadius.card),
          boxShadow: [
            if (inCall)
              EdrakShadows.callWarningCard.box
            else
              EdrakShadows.warningCard.box,
          ],
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(EdrakSpace.s16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Read at once when it comes, as one text with "Warning" in front.
                  Semantics(
                    container: true,
                    liveRegion: true,
                    button: onDetails != null,
                    label: Texts.warning,
                    child: GestureDetector(
                      onTap: onDetails,
                      behavior: HitTestBehavior.opaque,
                      child: _Words(title: title, line: line, inCall: inCall),
                    ),
                  ),
                  const SizedBox(height: EdrakSpace.s16),
                  Row(
                    children: [
                      Expanded(
                        child: EdrakPillButton(
                          first,
                          kind: EdrakPillKind.warningFirst,
                          onTap: onFirst,
                        ),
                      ),
                      const SizedBox(width: EdrakSpace.s8),
                      Expanded(
                        child: EdrakPillButton(
                          second,
                          kind: EdrakPillKind.warningSecond,
                          onTap: onSecond,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Positioned(
              top: 6,
              right: 4,
              child: EdrakPress(
                onTap: onHide,
                label: Texts.hideWarning,
                child: EdrakIcon(
                  EdrakIcons.close,
                  size: 20,
                  color: inCall
                      ? EdrakColours.cwCardInk2
                      : EdrakColours.wcardInk2,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Words extends StatelessWidget {
  const _Words({required this.title, required this.line, required this.inCall});

  final String title;
  final String line;
  final bool inCall;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      EdrakRing(
        colour: inCall ? EdrakColours.cwIconPulse : EdrakColours.wcardPulse,
        spread: inCall ? 16 : 14,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: inCall ? EdrakColours.cwIconBg : EdrakColours.wcardIconBg,
          ),
          child: EdrakIcon(
            EdrakIcons.mark,
            color: inCall ? EdrakColours.cwIconInk : EdrakColours.wcardIconInk,
          ),
        ),
      ),
      const SizedBox(width: EdrakSpace.s12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: EdrakType.titleCard600.copyWith(
                color: inCall ? EdrakColours.cwCardInk : EdrakColours.wcardInk,
              ),
            ),
            Text(
              line,
              style: EdrakType.note400.copyWith(
                color: inCall
                    ? EdrakColours.cwCardInk2
                    : EdrakColours.wcardInk2,
              ),
            ),
          ],
        ),
      ),
      // The place of the cross.
      const SizedBox(width: 36),
    ],
  );
}
