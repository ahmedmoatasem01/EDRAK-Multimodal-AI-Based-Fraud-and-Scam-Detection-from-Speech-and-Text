import 'package:flutter/widgets.dart';

import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/call_dock.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/texts.dart';

String _textOf({required bool checks}) =>
    checks ? Texts.noticeChecked : Texts.noticeNotChecked;

/// The question of rule R3. [checks] is false while no speech model is active: then there is nothing to agree to, only
/// "Continue", and the red button beside it ends the call as always.
class CallNoticePanel extends StatelessWidget {
  const CallNoticePanel({
    required this.checks,
    required this.onAccept,
    required this.onDecline,
    super.key,
  });

  final bool checks;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final yes = EdrakPillButton(
      checks ? Texts.accept : Texts.continueOn,
      height: 54,
      onTap: onAccept,
    );
    return Container(
      padding: const EdgeInsets.all(EdrakSpace.s20),
      decoration: BoxDecoration(
        color: EdrakColours.field,
        border: Border.all(color: EdrakColours.fieldLine),
        borderRadius: BorderRadius.circular(EdrakRadius.sheet),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // On a small phone with large text it scrolls. The buttons always stay.
          Flexible(
            child: SingleChildScrollView(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _textOf(checks: checks),
                  textAlign: TextAlign.center,
                  style: EdrakType.body400,
                ),
              ),
            ),
          ),
          const SizedBox(height: EdrakSpace.s20),
          Row(
            children: [
              if (checks)
                Expanded(
                  child: EdrakPillButton(
                    Texts.decline,
                    height: 54,
                    kind: EdrakPillKind.secondary,
                    onTap: onDecline,
                  ),
                )
              else
                EdrakEndButton(onTap: onDecline),
              const SizedBox(width: EdrakSpace.s12),
              Expanded(child: yes),
            ],
          ),
        ],
      ),
    );
  }
}

/// Only the text: while it rings, and for a few seconds after a break.
class CallNoticeText extends StatelessWidget {
  const CallNoticeText({required this.checks, super.key});

  final bool checks;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      _textOf(checks: checks),
      textAlign: TextAlign.center,
      style: EdrakType.note400.copyWith(color: EdrakColours.ink2),
    ),
  );
}
