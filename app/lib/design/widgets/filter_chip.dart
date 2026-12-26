import 'package:flutter/widgets.dart';

import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';
import 'press.dart';

class EdrakFilterChip extends StatelessWidget {
  const EdrakFilterChip(
    this.text, {
    required this.selected,
    required this.onTap,
    this.warning = false,
    super.key,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;

  /// The orange dot of "Flagged".
  final bool warning;

  @override
  Widget build(BuildContext context) => EdrakPress(
    onTap: onTap,
    selected: selected,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: EdrakColours.field,
        border: Border.all(color: EdrakColours.fieldLine),
        borderRadius: BorderRadius.circular(EdrakRadius.pill),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: EdrakLitPill(lit: selected)),
          Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(
              horizontal: EdrakSpace.s14,
              vertical: EdrakSpace.s6,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (warning) ...[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: EdrakColours.warn,
                    ),
                  ),
                  const SizedBox(width: 7),
                ],
                Text(
                  text,
                  style: EdrakType.label500.copyWith(
                    color: selected
                        ? EdrakColours.accentInk
                        : EdrakColours.chipInk,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// The white pill that grows behind what is chosen. Filters and footer use it.
class EdrakLitPill extends StatelessWidget {
  const EdrakLitPill({required this.lit, super.key});

  final bool lit;

  @override
  Widget build(BuildContext context) {
    final grow = EdrakMotions.footerPill.of(context);
    final fade = EdrakMotions.fade.of(context);
    return AnimatedOpacity(
      opacity: lit ? 1 : 0,
      duration: fade.duration,
      curve: fade.curve,
      child: AnimatedScale(
        scale: lit || reduceMotionOf(context) ? 1 : .6,
        duration: grow.duration,
        curve: grow.curve,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: EdrakColours.accent,
            borderRadius: BorderRadius.circular(EdrakRadius.pill),
          ),
        ),
      ),
    );
  }
}
