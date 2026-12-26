import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../tokens.dart';
import '../typography.dart';
import 'press.dart';
import 'waiting.dart';

enum EdrakPillKind {
  /// White. The one thing to do on a page.
  primary(EdrakColours.cta, EdrakColours.cta, EdrakColours.ctaInk),

  /// A thin line around it.
  secondary(EdrakColours.btn2, EdrakColours.btn2Line, EdrakColours.ink),

  /// The two buttons on an orange warning card.
  warningFirst(EdrakColours.wbtn, EdrakColours.wbtn, EdrakColours.wbtnInk),
  warningSecond(
    EdrakColours.wbtn2,
    EdrakColours.wbtn2Line,
    EdrakColours.wbtn2Ink,
  ),

  /// Only the text.
  plain(EdrakColours.fade0, EdrakColours.fade0, EdrakColours.ink);

  const EdrakPillKind(this.ground, this.line, this.ink);

  final Color ground;
  final Color line;
  final Color ink;

  bool get strong => switch (this) {
    primary || warningFirst || plain => true,
    secondary || warningSecond => false,
  };
}

class EdrakPillButton extends StatelessWidget {
  const EdrakPillButton(
    this.text, {
    required this.onTap,
    this.kind = EdrakPillKind.primary,
    this.icon,
    this.height = EdrakTouch.minTarget,
    this.small = false,
    this.wide = true,
    this.waiting = false,
    super.key,
  });

  final String text;

  /// Null means that it cannot be used now.
  final VoidCallback? onTap;
  final EdrakPillKind kind;
  final EdrakIcons? icon;

  /// 54 for the main buttons of a page, 48 elsewhere. It grows with the text.
  final double height;
  final bool small;

  /// Takes all the space there is, or only what the text needs.
  final bool wide;

  /// Its request runs: dots stand in the place of the text, and it cannot be pressed.
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final off = onTap == null || waiting;
    final ink = off ? EdrakColours.ink3 : kind.ink;
    final style = small
        ? (kind.strong ? EdrakType.buttonSmall600 : EdrakType.buttonSmall500)
        : (kind.strong ? EdrakType.body600 : EdrakType.body500);
    final icon = this.icon;
    return EdrakPress(
      onTap: off ? null : onTap,
      child: Container(
        width: wide ? double.infinity : null,
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.symmetric(
          horizontal: EdrakSpace.s16,
          vertical: EdrakSpace.s8,
        ),
        decoration: BoxDecoration(
          color: off && kind != EdrakPillKind.plain
              ? EdrakColours.btnSoft
              : kind.ground,
          border: Border.all(
            color: off && kind != EdrakPillKind.plain
                ? EdrakColours.btnSoft
                : kind.line,
          ),
          borderRadius: BorderRadius.circular(EdrakRadius.pill),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: EdrakWaiting(
            waiting: waiting,
            label: Texts.loading,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  EdrakIcon(icon, size: 18, color: ink),
                  const SizedBox(width: EdrakSpace.s8),
                ],
                Flexible(
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    // A long name in it would run over the round ends.
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: style.copyWith(color: ink),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
