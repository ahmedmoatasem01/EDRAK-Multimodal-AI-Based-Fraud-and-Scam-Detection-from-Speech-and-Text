import 'package:flutter/widgets.dart';

import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/texts.dart';

/// What EDRAK does with what it reads. The privacy owner writes the final text before task 10.2.
class PrivacyText extends StatelessWidget {
  const PrivacyText({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        Texts.draft,
        style: EdrakType.label500.copyWith(color: EdrakColours.cautionText),
      ),
      for (final part in Texts.privacy)
        Padding(
          padding: const EdgeInsets.only(top: EdrakSpace.s10),
          child: Text(
            part,
            style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
          ),
        ),
    ],
  );
}
