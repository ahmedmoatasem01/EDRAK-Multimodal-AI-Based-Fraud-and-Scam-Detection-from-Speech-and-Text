import 'package:flutter/widgets.dart';

import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/features/contacts/person_row.dart';

/// A line of a menu that opens something.
class MenuRow extends StatelessWidget {
  const MenuRow(
    this.text, {
    required this.onTap,
    this.opensPage = true,
    this.waiting = false,
    super.key,
  });

  final String text;
  final VoidCallback? onTap;

  /// Shows the arrow.
  final bool opensPage;

  /// Its request runs.
  final bool waiting;

  @override
  Widget build(BuildContext context) => EdrakPress(
    onTap: onTap,
    scale: 1,
    radius: EdrakRadius.small,
    pressedGround: EdrakColours.rowPress,
    child: Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(vertical: EdrakSpace.s8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: EdrakType.body400.copyWith(
                color: onTap == null ? EdrakColours.ink3 : EdrakColours.ink,
              ),
            ),
          ),
          if (waiting) const RowWaits(),
          if (opensPage)
            // The arrow of "Back", turned round.
            const RotatedBox(
              quarterTurns: 2,
              child: EdrakIcon(
                EdrakIcons.back,
                size: 18,
                color: EdrakColours.ink3,
              ),
            ),
        ],
      ),
    ),
  );
}
