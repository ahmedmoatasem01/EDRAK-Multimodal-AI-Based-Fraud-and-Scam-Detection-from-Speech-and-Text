import 'package:flutter/widgets.dart';

import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/texts.dart';

/// Says that there is no connection, above a list or a chat.
class OfflineLine extends StatelessWidget {
  const OfflineLine({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: EdrakSpace.screenSide,
        vertical: EdrakSpace.s8,
      ),
      child: Text(
        Texts.offline,
        style: EdrakType.label400.copyWith(color: EdrakColours.ink2),
      ),
    ),
  );
}
