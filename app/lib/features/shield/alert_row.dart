import 'package:flutter/widgets.dart';

import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/features/protection/warning_texts.dart';
import 'package:edrak/features/shell/times.dart';
import 'package:edrak/texts.dart';

/// One warning in "Recent": orange from WARN on, a yellow ring for a caution.
class AlertRow extends StatelessWidget {
  const AlertRow({
    required this.alert,
    required this.person,
    required this.now,
    required this.onTap,
    super.key,
  });

  final Alert alert;
  final Contact? person;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final warned = alert.decision.level.index >= Level.warn.index;
    final name = person?.name ?? '';
    final line = shortText(alert.decision);
    final time = listTime(context, alert.decision.decidedAt, now);
    return EdrakPress(
      onTap: onTap,
      label: '${warned ? Texts.warning : Texts.caution}. $name. $line. $time',
      scale: 1,
      radius: 0,
      pressedGround: EdrakColours.rowPress,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(
          horizontal: EdrakSpace.screenSide,
          vertical: EdrakSpace.s8,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: warned
                    ? EdrakColours.warnChipBg
                    : EdrakColours.cautionChipBg,
                border: Border.all(
                  width: 1.5,
                  color: warned
                      ? EdrakColours.warnChipLine
                      : EdrakColours.cautionChipLine,
                ),
              ),
              child: EdrakIcon(
                EdrakIcons.mark,
                size: 18,
                color: warned
                    ? EdrakColours.warnChipInk
                    : EdrakColours.cautionChipInk,
              ),
            ),
            const SizedBox(width: EdrakSpace.s12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EdrakType.buttonSmall500.copyWith(height: 21 / 15),
                  ),
                  const SizedBox(height: EdrakSpace.s2),
                  Text(
                    line,
                    style: EdrakType.label400.copyWith(
                      color: EdrakColours.ink2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: EdrakSpace.s12),
            Text(
              time,
              style: EdrakType.labelSmall400.copyWith(color: EdrakColours.ink3),
            ),
          ],
        ),
      ),
    );
  }
}
