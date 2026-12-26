import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';
import 'listening_bars.dart';

/// What EDRAK does during a call. "Protected" may only be used while the
/// listener is there with a real speech model (rule R10).
enum EdrakCallStatus {
  protected(
    Texts.protected,
    EdrakColours.chipSafeBg,
    EdrakColours.chipSafeLine,
    EdrakColours.chipSafeInk,
    EdrakColours.safe,
  ),
  flagged(
    Texts.flagged,
    EdrakColours.cwChipBg,
    EdrakColours.cwChipLine,
    EdrakColours.cwChipInk,
    EdrakColours.cwSafe,
  ),
  notChecked(
    Texts.notChecked,
    EdrakColours.chipSafeBg,
    EdrakColours.chipSafeLine,
    EdrakColours.ink2,
    EdrakColours.ink3,
  );

  const EdrakCallStatus(this.text, this.ground, this.line, this.ink, this.mark);

  final String text;
  final Color ground;
  final Color line;
  final Color ink;
  final Color mark;
}

class EdrakStatusChip extends StatelessWidget {
  const EdrakStatusChip(this.status, {super.key});

  final EdrakCallStatus status;

  @override
  Widget build(BuildContext context) {
    final motion = EdrakMotions.callToWarning.of(context);
    return Semantics(
      // The warning comes at the same moment, and nothing may be read before it.
      container: true,
      liveRegion: status != EdrakCallStatus.flagged,
      child: AnimatedContainer(
        duration: motion.duration,
        curve: motion.curve,
        constraints: const BoxConstraints(minHeight: 34),
        padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
        decoration: BoxDecoration(
          color: status.ground,
          border: Border.all(color: status.line),
          borderRadius: BorderRadius.circular(EdrakRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            EdrakIcon(EdrakIcons.mark, size: 15, color: status.mark),
            const SizedBox(width: EdrakSpace.s8),
            Text(
              status.text,
              style: EdrakType.label400.copyWith(color: status.ink),
            ),
            if (status != EdrakCallStatus.notChecked) ...[
              const SizedBox(width: EdrakSpace.s10),
              EdrakListeningBars(color: status.mark),
            ],
          ],
        ),
      ),
    );
  }
}
